#!/usr/bin/env python3
# Nivel do microfone ao vivo: roda o pw-cat (PCM s16 mono, 8 kHz) como processo filho e imprime o pico 0-100 cerca de 12 vezes
# por segundo, so quando o valor muda. O pw-cat nunca sobrevive a este script: morre no SIGTERM/SIGHUP/SIGINT, quando a saida
# fecha e, se o script for morto a forca, pelo PR_SET_PDEATHSIG (sem isso ele ficava gravando o microfone no escuro).
# Codigo de saida: 0 = parado de fora, 2 = sem pw-cat (pacote pipewire), 1 = o pw-cat terminou sozinho (sem microfone, PipeWire parado).
import sys, os, array, signal, shutil, subprocess, ctypes

CMD = ["pw-cat", "--record", "--rate", "8000", "--channels", "1", "--format", "s16", "--latency", "100ms", "-"]
chunk = 8000 // 12 * 2
ppid = os.getpid()


class Stop(Exception):
    pass


def stop(*_):
    raise Stop()


def child_setup():   # roda no filho, entre o fork e o exec
    try:
        ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, signal.SIGKILL)   # PR_SET_PDEATHSIG: morre junto com o pai
    except Exception:
        pass
    if os.getppid() != ppid:   # o pai ja morreu antes do prctl
        os._exit(1)


if not shutil.which("pw-cat"):
    os._exit(2)
for s in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
    signal.signal(s, stop)
proc = subprocess.Popen(CMD, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, preexec_fn=child_setup)
code = 1
last = -1
try:
    while True:
        d = proc.stdout.read(chunk)
        if not d:
            break
        d = d[: len(d) // 2 * 2]
        a = array.array("h"); a.frombytes(d)
        pk = max((abs(x) for x in a), default=0)
        v = min(100, int((pk / 32768.0) ** 0.5 * 25) * 4)   # raiz: sons baixos aparecem mais; passos de 4 (menos redesenho)
        if v != last:
            print(v, flush=True); last = v
except (Stop, BrokenPipeError):
    code = 0
finally:
    try:
        proc.kill()
        proc.wait()
    except Exception:
        pass
os._exit(code)
