#!/usr/bin/env python3
# Coletor compartilhado pelo SysInfo.qml: uma linha JSON por segundo enquanto houver consumidores.
# Sem dependencias alem do Python; a GPU NVIDIA vem do nvidia-smi, a AMD do sysfs do amdgpu.
import glob, json, os, platform, shutil, subprocess, sys, time

def read(p, d=""):
    try:
        with open(p) as f:
            return f.read()
    except OSError:
        return d

def cpu_times():
    with open("/proc/stat") as stats:
        v = [int(x) for x in stats.readline().split()[1:]]
    idle = v[3] + (v[4] if len(v) > 4 else 0)
    return idle, sum(v)

def meminfo():
    m = {}
    for line in read("/proc/meminfo").splitlines():
        k, _, rest = line.partition(":")
        m[k] = int(rest.split()[0]) * 1024 if rest.strip() else 0
    return m

def cpu_sensor():
    base = "/sys/class/hwmon"
    try:
        for h in sorted(os.listdir(base)):
            name = read(f"{base}/{h}/name").strip()
            if name in ("coretemp", "k10temp", "zenpower", "cpu_thermal"):
                path = f"{base}/{h}/temp1_input"
                if os.path.isfile(path):
                    return path
    except OSError:
        pass
    return None

def net_bytes():
    rx = tx = 0
    for line in read("/proc/net/dev").splitlines()[2:]:
        name, _, rest = line.partition(":")
        name = name.strip()
        if name == "lo" or name.startswith(("veth", "docker", "br-", "virbr")):
            continue
        f = rest.split()
        rx += int(f[0]); tx += int(f[8])
    return rx, tx

def disks():
    seen, out = set(), []
    for line in read("/proc/mounts").splitlines():
        dev, mnt, fs = line.split()[:3]
        if fs not in ("ext4", "btrfs", "xfs", "f2fs", "ntfs3", "ntfs", "exfat", "vfat") or dev in seen:
            continue
        if mnt.startswith(("/boot", "/efi", "/var", "/snap")):
            continue
        seen.add(dev)
        try:
            s = os.statvfs(mnt)
        except OSError:
            continue
        total = s.f_blocks * s.f_frsize
        used = total - s.f_bfree * s.f_frsize
        if total > 0:
            out.append({"mount": mnt.replace("\\040", " "), "used": used, "total": total})
    return out

GPU = bool(shutil.which("nvidia-smi"))
# um nvidia-smi so, de longa duracao (-lms): abrir um processo novo a cada leitura reinicia o NVML toda vez,
# o que custa CPU e pode causar engasgos de quadro na NVIDIA. Uma thread le a ultima linha.
_gpu_last = None
def _gpu_reader():
    import threading
    def run():
        global _gpu_last
        while True:
            try:
                p = subprocess.Popen(["nvidia-smi", "--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu",
                                      "--format=csv,noheader,nounits", "-lms", "2000"],
                                     stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
                for line in p.stdout:
                    try:
                        n, u, mu, mt, t = [x.strip() for x in line.strip().split(",")]
                        # int(float()): drivers novos mandam a temperatura com casas ("44.99") e o int() direto descartava a linha
                        num = lambda x: int(float(x))
                        _gpu_last = {"name": n, "usage": num(u), "memUsed": num(mu) * 1048576, "memTotal": num(mt) * 1048576, "temp": num(t)}
                    except Exception:
                        pass
                p.wait()
            except Exception:
                pass
            time.sleep(10)   # nvidia-smi saiu (driver recarregado?): tenta de novo depois
    threading.Thread(target=run, daemon=True).start()
if GPU:
    _gpu_reader()

# AMD (amdgpu): uso, VRAM e temperatura direto do sysfs, sem processo nenhum (Intel nao expoe o uso ali)
AMD = None if GPU else next((d for d in sorted(glob.glob("/sys/class/drm/card[0-9]*/device"))
                             if os.path.exists(d + "/gpu_busy_percent")), None)
def amd_gpu():
    try:
        name = read(AMD + "/product_name").strip() or "AMD Radeon"
        temp = next((int(read(h).strip()) // 1000 for h in sorted(glob.glob(AMD + "/hwmon/hwmon*/temp1_input"))), 0)
        return {"name": name, "usage": int(read(AMD + "/gpu_busy_percent").strip()),
                "memUsed": int(read(AMD + "/mem_info_vram_used", "0").strip() or 0),
                "memTotal": int(read(AMD + "/mem_info_vram_total", "0").strip() or 0), "temp": temp}
    except (ValueError, TypeError):
        return None

def static():
    model = ""
    for line in read("/proc/cpuinfo").splitlines():
        if line.startswith("model name"):
            model = line.split(":", 1)[1].strip(); break
    distro = ""
    for line in read("/etc/os-release").splitlines():
        if line.startswith("PRETTY_NAME="):
            distro = line.split("=", 1)[1].strip('"')
    return {"cpuModel": model, "cores": os.cpu_count(), "distro": distro, "kernel": platform.release(),
            "wm": os.environ.get("XDG_CURRENT_DESKTOP", ""), "host": platform.node()}

def main():
    st = static()
    idle0, tot0 = cpu_times()
    rx0, tx0 = net_bytes()
    t0 = time.monotonic()
    sensor = None
    tick = 0
    while True:
        time.sleep(1)
        idle1, tot1 = cpu_times()
        rx1, tx1 = net_bytes()
        t1 = time.monotonic()
        dt = max(0.001, t1 - t0)
        cpu = 0 if tot1 == tot0 else round(100 * (1 - (idle1 - idle0) / (tot1 - tot0)), 1)
        m = meminfo()
        if sensor is None and tick % 10 == 0:
            sensor = cpu_sensor()
        temp = None
        if sensor:
            try:
                temp = round(int(read(sensor)) / 1000)
            except ValueError:
                sensor = None
        out = {
            "cpu": cpu, "cpuTemp": temp,
            "memUsed": m.get("MemTotal", 0) - m.get("MemAvailable", 0), "memTotal": m.get("MemTotal", 0),
            "swapUsed": m.get("SwapTotal", 0) - m.get("SwapFree", 0), "swapTotal": m.get("SwapTotal", 0),
            "rx": max(0, (rx1 - rx0) / dt), "tx": max(0, (tx1 - tx0) / dt),
            "load": [round(x, 2) for x in os.getloadavg()],
            "uptime": float(read("/proc/uptime", "0").split()[0]),
            "gpu": _gpu_last if GPU else amd_gpu() if AMD else None,
        }
        if tick % 10 == 0:
            out["disks"] = disks()
        if tick == 0:
            out["static"] = st
        print(json.dumps(out), flush=True)
        idle0, tot0, rx0, tx0, t0 = idle1, tot1, rx1, tx1, t1
        tick += 1

if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
