#!/usr/bin/env python3
# Ajudante do gerenciador de arquivos: JSON por linha (stdin = pedidos, stdout = respostas e eventos).
# Rodar: python3 -I -B -u helper.py. Thread principal = GLib.MainLoop; uma thread le o stdin; trabalho pesado em threads.
# Nada aqui apaga arquivo do usuario: so "delete"/"emptytrash" apagam, e so de trash:///. Mover pasta entre discos
# manda a origem para a lixeira. Excecao: o pedaco incompleto de uma copia cancelada (criado pela propria copia).
import locale
import codecs, collections, datetime, errno, hashlib, json, os, pwd, grp, re, stat, sys, threading, time, urllib.parse
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts")))
import thumbs
import gi
gi.require_version("Gio", "2.0")
gi.require_version("GioUnix", "2.0")
from gi.repository import Gio, GioUnix, GLib

try:
    locale.setlocale(locale.LC_ALL, "")   # descricoes e erros do Gio no idioma do usuario
except locale.Error:
    pass
IOE = Gio.IOErrorEnum
NOFOLLOW = Gio.FileQueryInfoFlags.NOFOLLOW_SYMLINKS
CPFLAGS = Gio.FileCopyFlags.NOFOLLOW_SYMLINKS | Gio.FileCopyFlags.ALL_METADATA
THUMB_DIR = os.path.expanduser("~/.cache/quickshell-mine/thumbs/files")
NATIVE_TYPES = {"application/x-executable", "application/x-pie-executable",
                "application/vnd.appimage", "application/x-iso9660-appimage"}
TRASH = "trash:///"

# ---------- saida ----------
_wlock = threading.Lock()


def emit(obj):
    try:
        b = (json.dumps(obj, ensure_ascii=False) + "\n").encode("utf-8")
    except UnicodeEncodeError:
        b = (json.dumps(obj) + "\n").encode("ascii")  # nome com bytes invalidos: escapa
    with _wlock:
        try:
            mv = memoryview(b)
            while mv:
                mv = mv[os.write(1, mv):]
        except OSError:
            os._exit(0)  # o QML fechou o pipe


def reply(i, **kw):
    emit(dict(ev="reply", id=i, **kw))


def reply_err(i, msg):
    emit({"ev": "reply", "id": i, "error": msg})


# ---------- erros em pt-BR ----------
_GIO = {
    IOE.EXISTS: "Já existe um item com esse nome", IOE.PERMISSION_DENIED: "Sem permissão",
    IOE.NOT_FOUND: "Item não encontrado", IOE.NO_SPACE: "Sem espaço no disco", IOE.BUSY: "Em uso por outro programa",
    IOE.NOT_SUPPORTED: "Operação não suportada aqui", IOE.CANCELLED: "Cancelado", IOE.IS_DIRECTORY: "É uma pasta",
    IOE.NOT_DIRECTORY: "Não é uma pasta", IOE.NOT_EMPTY: "A pasta não está vazia", IOE.READ_ONLY: "Local somente leitura",
    IOE.INVALID_FILENAME: "Nome inválido", IOE.FILENAME_TOO_LONG: "Nome longo demais",
    IOE.WOULD_MERGE: "Já existe uma pasta com esse nome", IOE.WOULD_RECURSE: "Pasta entre discos diferentes",
    IOE.NOT_MOUNTED: "Local não montado", IOE.TIMED_OUT: "Tempo esgotado", IOE.NOT_REGULAR_FILE: "Não é um arquivo comum",
    IOE.TOO_MANY_OPEN_FILES: "Arquivos abertos demais", IOE.ALREADY_MOUNTED: "Já está montado",
    IOE.FAILED_HANDLED: "Operação recusada",
}
_GIO = {int(k): v for k, v in _GIO.items()}
_ERRNO = {
    errno.EACCES: "Sem permissão", errno.EPERM: "Sem permissão", errno.ENOENT: "Item não encontrado",
    errno.EEXIST: "Já existe um item com esse nome", errno.ENOSPC: "Sem espaço no disco", errno.EROFS: "Local somente leitura",
    errno.ENOTDIR: "Não é uma pasta", errno.EISDIR: "É uma pasta", errno.ENOTEMPTY: "A pasta não está vazia",
    errno.ENAMETOOLONG: "Nome longo demais", errno.EBUSY: "Em uso por outro programa", errno.EXDEV: "Pasta entre discos diferentes",
}


class Cancelled(Exception):
    pass


class UserErr(Exception):
    pass


def is_cancel(e):
    return isinstance(e, Cancelled) or (isinstance(e, GLib.Error) and e.matches(Gio.io_error_quark(), IOE.CANCELLED))


def errmsg(e):
    if isinstance(e, str):
        return e
    if isinstance(e, GLib.Error):
        if e.domain == "g-io-error-quark" and int(e.code) in _GIO:
            return _GIO[int(e.code)]
        return (e.message or "Erro").split(":")[-1].strip()[:160] or "Erro"
    if isinstance(e, OSError):
        return _ERRNO.get(e.errno) or (e.strerror or "Erro de leitura/escrita")
    if isinstance(e, Cancelled):
        return "Cancelado"
    if isinstance(e, UserErr):
        return str(e)
    if isinstance(e, (KeyError, TypeError, ValueError)):
        return "Pedido inválido"
    return "Erro: " + str(e)[:120]


def trash_msg(e):
    if isinstance(e, GLib.Error) and e.matches(Gio.io_error_quark(), IOE.NOT_SUPPORTED):
        return "Este local não tem lixeira"
    return errmsg(e)


# ---------- utilitarios ----------
def gf(p):
    if re.match(r"^[A-Za-z][A-Za-z0-9+.-]*://", p):
        return Gio.File.new_for_uri(p)
    return Gio.File.new_for_path(p)


def norm(p):
    if not isinstance(p, str) or not p:
        raise ValueError("caminho")
    return os.path.abspath(p)


def get(m, k, typ, default=None):
    v = m.get(k, default)
    if v is None:
        v = default
    if typ is int and isinstance(v, float) and v.is_integer():
        v = int(v)
    if not isinstance(v, typ) or (typ is int and isinstance(v, bool)):
        raise ValueError(k)
    return v


def get_list(m, k):
    v = get(m, k, list)
    if not all(isinstance(x, str) for x in v):
        raise ValueError(k)
    return v


def split_name(name, isdir):
    if isdir:
        return name, ""
    mt = re.match(r"^(.+?)(\.tar\.[A-Za-z0-9]+)$", name)
    if mt:
        return mt.group(1), mt.group(2)
    return os.path.splitext(name)


def free_name(dest, name, isdir, fmt, first=2, strip=None):
    # primeiro nome livre em dest: fmt(base, n) + ext
    base, ext = split_name(name, isdir)
    if strip:
        base = re.sub(strip, "", base) or base
    n = first
    while True:
        cand = fmt(base, n) + ext
        if not os.path.lexists(os.path.join(dest, cand)):
            return os.path.join(dest, cand)
        n += 1


def fmt_copy(b, n):
    return "%s (cópia)" % b if n == 1 else "%s (cópia %d)" % (b, n)


def samedir(a, b):
    try:
        return os.path.samefile(a, b)
    except OSError:
        return os.path.abspath(a) == os.path.abspath(b)


def inside(child, parent):
    c, p = os.path.realpath(child), os.path.realpath(parent)
    return c == p or c.startswith(p.rstrip("/") + "/")


def icon_names(icon):
    return list(icon.get_names()) if isinstance(icon, Gio.ThemedIcon) else []


def icon_one(icon):
    if isinstance(icon, Gio.ThemedIcon):
        n = icon.get_names()
        return n[0] if n else ""
    if isinstance(icon, Gio.FileIcon):
        return icon.get_file().get_path() or ""
    return ""


def u64(fi, a):
    return int(fi.get_attribute_uint64(a)) if fi.has_attribute(a) else 0


def trash_items():
    t = Gio.File.new_for_uri(TRASH)
    en = t.enumerate_children("standard::name,standard::display-name,standard::type,standard::size,trash::orig-path,trash::deletion-date", 0, None)
    out = []
    for i in en:
        raw = i.get_attribute_byte_string("trash::orig-path") or ""
        ds = i.get_attribute_as_string("trash::deletion-date") or ""
        try:
            date = int(datetime.datetime.strptime(ds, "%Y-%m-%dT%H:%M:%S").timestamp())
        except ValueError:
            date = 0
        out.append({"name": i.get_display_name(), "uri": t.get_child(i.get_name()).get_uri(), "orig": raw, "date": date,
                    "isDir": i.get_file_type() == Gio.FileType.DIRECTORY, "size": int(i.get_size())})
    en.close(None)
    return out


def okey(p):
    return os.path.join(os.path.realpath(os.path.dirname(p)), os.path.basename(p))


def find_trash_uris(origs):
    # para cada orig, a uri da entrada mais nova da lixeira com esse caminho de origem
    want = {okey(o): o for o in origs}
    best = {}
    for it in trash_items():
        if not it["orig"]:
            continue
        k = okey(it["orig"])
        if k in want and (k not in best or it["date"] >= best[k][0]):
            best[k] = (it["date"], it["uri"])
    return {want[k]: v[1] for k, v in best.items()}


# ---------- registro de pedidos ----------
_reg = threading.Lock()
_ids = {}      # id -> Gio.Cancellable
_jobs = {}     # job -> Job
_active = [0]
pool = ThreadPoolExecutor(max_workers=32)
_search = [None]  # (id, Cancellable) da busca atual


def submit(fn, *a):
    def run():
        with _reg:
            _active[0] += 1
        try:
            fn(*a)
        finally:
            with _reg:
                _active[0] -= 1
    pool.submit(run)


def run_id(fn, m):
    i = m.get("id")
    cancel = Gio.Cancellable()
    with _reg:
        _ids[i] = cancel
    try:
        r = fn(m, cancel)
        if r is not None:
            reply(i, **r)
    except Exception as e:
        reply_err(i, errmsg(e))
    finally:
        with _reg:
            if _ids.get(i) is cancel:
                _ids.pop(i, None)


def bad(m, msg):
    i = m.get("id") if isinstance(m, dict) else None
    if isinstance(i, int):
        reply_err(i, msg)
    elif isinstance(m, dict) and isinstance(m.get("job"), int):
        emit({"ev": "job", "job": m["job"], "state": "done", "created": [], "moved": [], "replaced": [], "trashed": [],
              "restored": [], "errors": [{"path": "", "msg": msg}], "cancelled": False})
    else:
        emit({"ev": "error", "msg": msg})


# ---------- miniaturas ----------
IMG_EXT = {".jpg", ".jpeg", ".jpe", ".jfif", ".png", ".webp", ".gif", ".bmp", ".tif", ".tiff", ".avif", ".ico", ".apng", ".ppm", ".pgm", ".pbm", ".tga", ".qoi", ".dds", ".heic", ".heif", ".jxl"}
VID_EXT = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v", ".wmv", ".flv", ".mpg", ".mpeg", ".ogv", ".3gp"}


class ThumbQueue:
    # fila LIFO sem duplicatas, n threads
    def __init__(self, n):
        self.cv = threading.Condition()
        self.q = collections.OrderedDict()
        self.running = set()
        self.bad = set()
        self.stop = False
        for _ in range(n):
            threading.Thread(target=self.work, daemon=True).start()

    def put(self, key, job):
        with self.cv:
            if key in self.running:
                return
            self.q[key] = job
            self.q.move_to_end(key)
            self.cv.notify()

    def drop(self, path):
        with self.cv:
            for k in [k for k in self.q if k[0] == path]:
                del self.q[k]

    def work(self):
        while True:
            with self.cv:
                while not self.q and not self.stop:
                    self.cv.wait()
                if self.stop:
                    return
                key, job = self.q.popitem(last=True)
                self.running.add(key)
            url = ""
            try:
                base, path, size, kind = job
                out = base + ".jpg"
                if kind == "img":
                    out = thumbs.make(out, path, size, size, "fit")
                elif kind == "vid":
                    out = thumbs.video(out, path, size)
                else:
                    out = thumbs.pdf(out, path, size)
                url = "file://" + urllib.parse.quote(out)
            except Exception:
                self.bad.add(job[0])
            finally:
                with self.cv:
                    self.running.discard(key)
            emit({"ev": "thumb", "path": key[0], "size": key[1], "url": url})


tq = ThumbQueue(3)


def h_thumb(m):
    p = get(m, "path", str)
    size = max(16, min(2048, get(m, "size", int, 256)))

    def send(url):
        emit({"ev": "thumb", "path": p, "size": size, "url": url})
    ext = os.path.splitext(p)[1].lower()
    kind = "img" if ext in IMG_EXT else "vid" if ext in VID_EXT else "pdf" if ext == ".pdf" else None
    if kind is None:
        return send("")  # inclui svg: o QML desenha sozinho
    try:
        st = os.stat(p)
    except OSError:
        return send("")
    if not stat.S_ISREG(st.st_mode):
        return send("")
    h = hashlib.sha1(("%s\0%d\0%d\0%d\0%d" % (p, st.st_ino, st.st_size, st.st_mtime_ns, size)).encode("utf-8", "surrogateescape")).hexdigest()
    base = os.path.join(THUMB_DIR, h)
    for e in (".jpg", ".png"):
        if os.path.exists(base + e):
            return send("file://" + urllib.parse.quote(base + e))
    if base in tq.bad:
        return send("")
    tq.put((p, size), (base, p, size, kind))


def h_unthumb(m):
    tq.drop(get(m, "path", str))


# ---------- informacao ----------
def q_info(p, attrs, follow=True):
    return gf(p).query_info(attrs, 0 if follow else NOFOLLOW, None)


def h_info(m, cancel):
    p = get(m, "path", str)
    target = ""
    try:
        lfi = q_info(p, "standard::symlink-target,standard::is-symlink", False)
        if lfi.get_is_symlink():
            target = lfi.get_symlink_target() or ""
    except GLib.Error:
        lfi = None
    attrs = "standard::*,time::*,unix::*,owner::*,access::*"
    try:
        fi = q_info(p, attrs, True)
    except GLib.Error:
        if lfi is None:
            raise
        fi = q_info(p, attrs, False)  # link quebrado
    ct = fi.get_content_type() or "application/octet-stream"
    icon = fi.get_icon() or Gio.content_type_get_icon(ct)
    mode = int(fi.get_attribute_uint32("unix::mode")) if fi.has_attribute("unix::mode") else 0
    uid = int(fi.get_attribute_uint32("unix::uid")) if fi.has_attribute("unix::uid") else -1
    gid = int(fi.get_attribute_uint32("unix::gid")) if fi.has_attribute("unix::gid") else -1
    owner = fi.get_attribute_string("owner::user") or ""
    group = fi.get_attribute_string("owner::group") or ""
    if not owner and uid >= 0:
        try:
            owner = pwd.getpwuid(uid).pw_name
        except KeyError:
            owner = str(uid)
    if not group and gid >= 0:
        try:
            group = grp.getgrgid(gid).gr_name
        except KeyError:
            group = str(gid)
    default_app = Gio.AppInfo.get_default_for_type(ct, False) if m.get("includeDefault") and fi.get_file_type() == Gio.FileType.REGULAR else None
    return {"nativeType": ct in NATIVE_TYPES, "defaultApp": app_dict(default_app) if default_app else None, "regular": fi.get_file_type() == Gio.FileType.REGULAR,
            "type": ct, "desc": Gio.content_type_get_description(ct), "icons": icon_names(icon), "size": int(fi.get_size()),
            "mtime": u64(fi, "time::modified"), "atime": u64(fi, "time::access"), "btime": u64(fi, "time::created"),
            "mode": stat.filemode(mode)[1:] if mode else "", "octal": "%o" % (mode & 0o7777) if mode else "",
            "owner": owner, "group": group, "target": target, "isDir": fi.get_file_type() == Gio.FileType.DIRECTORY,
            "bits": mode & 0o7777, "mine": uid == os.getuid() or os.getuid() == 0,
            "canWrite": bool(fi.get_attribute_boolean("access::can-write")) if fi.has_attribute("access::can-write") else False}


def app_dict(a):
    f = a.get_filename() if hasattr(a, "get_filename") else None
    return {"id": a.get_id() or "", "name": a.get_display_name() or a.get_name(), "icon": icon_one(a.get_icon()), "file": f or ""}


def h_open_native(m, cancel):
    f = gf(get(m, "path", str))
    path = f.get_path()
    if not path:
        return {"launched": False}

    fi = f.query_info("standard::type,standard::content-type", 0, cancel)
    if fi.get_file_type() != Gio.FileType.REGULAR or fi.get_content_type() not in NATIVE_TYPES:
        return {"launched": False}

    # O nome e o bit +x tambem podem pertencer a documentos. Confira o ELF e seu ponto de entrada.
    with open(path, "rb") as binary:
        head = binary.read(32)
    if len(head) < 32 or head[:4] != b"\x7fELF" or head[4] not in (1, 2) or head[5] not in (1, 2):
        return {"launched": False}
    endian = "little" if head[5] == 1 else "big"
    elf_type = int.from_bytes(head[16:18], endian)  # ET_EXEC ou ET_DYN (PIE)
    entry_size = 4 if head[4] == 1 else 8
    if elf_type not in (2, 3) or not any(head[24:24 + entry_size]):
        return {"launched": False}

    if Gio.AppInfo.get_default_for_type(fi.get_content_type(), False):
        return {"launched": False}
    if not os.access(path, os.X_OK):
        raise UserErr("Sem permissão para executar. Confira a opção de execução em Propriedades.")
    # O stdout do ajudante e reservado ao protocolo JSON com o Arquivos.
    launcher = Gio.SubprocessLauncher.new(Gio.SubprocessFlags.STDOUT_SILENCE | Gio.SubprocessFlags.STDERR_SILENCE)
    launcher.set_cwd(os.path.dirname(path))
    launcher.spawnv([path])
    return {"launched": True}


def h_apps(m, cancel):
    p = get(m, "path", str)
    ct = q_info(p, "standard::content-type").get_content_type() or "application/octet-stream"
    d = Gio.AppInfo.get_default_for_type(ct, False)
    dflt = app_dict(d) if d else None
    seen = {dflt["id"]} if dflt else set()
    apps = []
    for lst in (Gio.AppInfo.get_recommended_for_type(ct), Gio.AppInfo.get_all_for_type(ct), Gio.AppInfo.get_fallback_for_type(ct)):
        for a in lst:
            aid = a.get_id() or ""
            if aid in seen or not a.should_show():
                continue
            seen.add(aid)
            apps.append(app_dict(a))
    others = []
    for a in Gio.AppInfo.get_all():
        aid = a.get_id()
        if aid and aid not in seen and a.should_show() and (a.supports_files() or a.supports_uris()):
            seen.add(aid)
            others.append(app_dict(a))
    others.sort(key=lambda app: locale.strxfrm(app["name"]))
    return {"type": ct, "default": dflt, "apps": apps + others}


def h_set_default(m, cancel):
    path, expected, app_id = (get(m, k, str) for k in ("path", "type", "app"))
    fi = gf(path).query_info("standard::type,standard::content-type", 0, cancel)
    ct = fi.get_content_type() or "application/octet-stream"
    if fi.get_file_type() != Gio.FileType.REGULAR or ct != expected:
        raise UserErr("O tipo do arquivo mudou. Abra o seletor novamente.")
    try:
        app = GioUnix.DesktopAppInfo.new(app_id)
    except TypeError:  # PyGObject traduz o retorno nulo deste construtor
        app = None
    if not app:
        raise UserErr("O aplicativo não está mais instalado.")
    if not app.set_as_default_for_type(ct):
        raise UserErr("Não foi possível salvar o aplicativo padrão.")
    return {"app": app_dict(app)}


def h_du(m, cancel):
    paths = get_list(m, "paths")
    size = files = dirs = 0
    for p in paths:
        stack = [norm(p)]
        first = True
        while stack:
            d = stack.pop()
            if cancel.is_cancelled():
                raise Cancelled()
            try:
                st = os.lstat(d)
            except OSError:
                continue
            if not stat.S_ISDIR(st.st_mode):
                size += st.st_size
                files += 1
                continue
            if not first:
                dirs += 1
            first = False
            try:
                with os.scandir(d) as it:
                    for e in it:
                        try:
                            if e.is_dir(follow_symlinks=False):
                                stack.append(e.path)
                            else:
                                size += e.stat(follow_symlinks=False).st_size
                                files += 1
                        except OSError:
                            pass
            except OSError:
                pass
    return {"bytes": size, "files": files, "dirs": dirs}


def h_fs(m, cancel):
    v = os.statvfs(get(m, "path", str))
    return {"free": v.f_bavail * v.f_frsize, "total": v.f_blocks * v.f_frsize}


def h_read(m, cancel):
    p = get(m, "path", str)
    mx = max(1, min(4000000, get(m, "max", int, 200000)))
    with open(p, "rb") as f:
        data = f.read(mx + 1)
    if b"\0" in data[:8192]:
        return {"text": "", "truncated": False, "binary": True}
    trunc = len(data) > mx
    data = data[:mx]
    dec = codecs.getincrementaldecoder("utf-8")("replace")
    text = dec.decode(data, final=not trunc)
    out = {"text": text, "truncated": trunc, "binary": False}
    pal = m.get("hl")
    if isinstance(pal, dict) and len(text) <= HL_MAX:
        try:
            out["html"] = highlight(text, get(m, "ext", str, "").lower(), pal)
        except Exception:
            pass
    return out


# ---------- realce de sintaxe (pre-visualizacao) ----------
# Pequeno e por familia de linguagem: comentario, texto, numero, palavra-chave (e titulo/codigo no Markdown).
# As cores vem do QML (tema); sem pygments de proposito (nada instalado alem do que o shell ja usa).
HL_MAX = 60000
_KW = set("""if else elif for while do return break continue switch case default goto try catch except finally throw throws raise
with as in is not and or new delete class struct enum union interface trait impl fn func function def lambda let var const val
static public private protected internal virtual override abstract final sealed readonly mut ref pub use mod crate super self this
import from export package module namespace using include require extends implements typedef type template typename auto void
int long short char float double bool boolean string str byte unsigned signed async await yield defer go chan select range map
match where loop unsafe extern inline volatile register sizeof typeof instanceof local then end elseif until repeat nil null none
true false True False None undefined property signal readonly required alias component pragma echo fi esac done""".split())
_FAM = {"c": "c", "h": "c", "cpp": "c", "cc": "c", "cxx": "c", "hpp": "c", "hh": "c", "rs": "c", "go": "c", "java": "c", "kt": "c",
        "js": "c", "mjs": "c", "cjs": "c", "ts": "c", "tsx": "c", "jsx": "c", "qml": "c", "cs": "c", "swift": "c", "glsl": "c",
        "frag": "c", "vert": "c", "css": "c", "scss": "c", "json": "c", "jsonc": "c", "zig": "c", "php": "c", "dart": "c",
        "py": "hash", "sh": "hash", "bash": "hash", "zsh": "hash", "fish": "hash", "rb": "hash", "pl": "hash", "toml": "hash",
        "yaml": "hash", "yml": "hash", "conf": "hash", "nix": "hash", "r": "hash", "cmake": "hash", "desktop": "hash", "ini": "hash",
        "lua": "dash", "sql": "dash", "hs": "dash", "html": "ml", "htm": "ml", "xml": "ml", "svg": "ml", "md": "md", "markdown": "md"}
_COM = {"c": r"//[^\n]*|/\*[\s\S]*?\*/", "hash": r"#[^\n]*", "dash": r"--[^\n]*", "ml": r"<!--[\s\S]*?-->", "md": r"(?!x)x"}
_STR = r'"""[\s\S]*?"""|\'\'\'[\s\S]*?\'\'\'|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|`(?:\\.|[^`\\])*`'
_NUM = r"\b0[xX][0-9a-fA-F_]+\b|\b\d[\d_]*(?:\.\d+)?(?:[eE][+-]?\d+)?\b"
_RX = {}


def _rx(fam):
    if fam not in _RX:
        if fam == "md":
            pat = r"(?P<kw>^#{1,6} [^\n]*)|(?P<str>`[^`\n]+`|```[\s\S]*?```)|(?P<num>\*\*[^*\n]+\*\*)"
        elif fam == "ml":
            pat = r"(?P<com>" + _COM["ml"] + r")|(?P<str>" + _STR + r")|(?P<kw></?[A-Za-z][\w:.-]*|/?>)"
        else:
            pat = r"(?P<com>" + _COM[fam] + r")|(?P<str>" + _STR + r")|(?P<num>" + _NUM + r")|(?P<word>[A-Za-z_]\w*)"
        _RX[fam] = re.compile(pat, re.M)
    return _RX[fam]


def highlight(text, ext, pal):
    fam = _FAM.get(ext)
    esc = lambda t: t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    if not fam:
        return None
    col = {k: str(pal.get(k, "")) for k in ("kw", "str", "num", "com")}
    out, pos = [], 0
    for mt in _rx(fam).finditer(text):
        kind = mt.lastgroup
        if kind == "word":
            if mt.group() not in _KW:
                continue
            kind = "kw"
        out.append(esc(text[pos:mt.start()]))
        style = "color:" + col[kind] + (";font-style:italic" if kind == "com" else ";font-weight:600" if kind == "kw" else "")
        out.append('<span style="' + style + '">' + esc(mt.group()) + "</span>")
        pos = mt.end()
    out.append(esc(text[pos:]))
    return "<pre>" + "".join(out) + "</pre>"


# ---------- cor de pasta (metadados do gio: nada e escrito dentro da pasta; copiar/mover com o Gio leva junto) ----------
COLOR_ATTR = "metadata::mine-color"


def h_colors(m, cancel):
    d = get(m, "dir", str)
    out = {}
    en = Gio.File.new_for_path(d).enumerate_children("standard::name," + COLOR_ATTR, NOFOLLOW, cancel)
    for info in en:
        v = info.get_attribute_string(COLOR_ATTR)
        if v:
            out[os.path.join(d, info.get_name())] = v
    en.close(None)
    return {"colors": out}


def h_execs(m, cancel):
    # arquivos com permissao de execucao na pasta: binario (nao comeca com "#!") ou script (comeca). Le 2 bytes de cada
    d = get(m, "dir", str)
    bins, scripts = [], []
    with os.scandir(d) as it:
        for e in it:
            if cancel.is_cancelled():
                break
            try:
                if not e.is_file() or not (e.stat().st_mode & 0o111):
                    continue
                with open(e.path, "rb") as f:
                    head = f.read(2)
            except OSError:
                continue
            (scripts if head == b"#!" else bins).append(e.path)
    return {"bins": bins, "scripts": scripts}


def h_chmod(m, cancel):
    p = get(m, "path", str)
    os.chmod(p, int(m.get("mode")) & 0o7777)
    st = os.stat(p)
    return {"bits": st.st_mode & 0o7777, "mode": stat.filemode(st.st_mode)[1:], "octal": "%o" % (st.st_mode & 0o7777)}


def h_setcolor(m, cancel):
    v = str(m.get("value") or "")
    errs = []
    for p in m.get("paths") or []:
        f = Gio.File.new_for_path(str(p))
        try:
            if v:
                f.set_attribute_string(COLOR_ATTR, v, NOFOLLOW, cancel)
            else:
                f.set_attribute(COLOR_ATTR, Gio.FileAttributeType.INVALID, None, NOFOLLOW, cancel)
        except GLib.Error as e:
            errs.append({"path": str(p), "msg": e.message})
    return {"errors": errs}


def h_trashlist(m, cancel):
    items = trash_items()
    items.sort(key=lambda x: -x["date"])
    return {"items": items}


# ---------- busca ----------
def h_search_run(m, cancel):
    i = m["id"]
    root = norm(get(m, "root", str))
    words = [w.casefold() for w in get(m, "q", str, "").split()]
    hidden = bool(m.get("hidden", False))
    mx = max(1, get(m, "max", int, 2000))
    skip = {"/proc", "/sys", "/dev"} if root == "/" else set()
    dq = collections.deque([root])
    batch, count, last, trunc = [], 0, time.monotonic(), False

    def flush():
        nonlocal batch, last
        if batch:
            emit({"ev": "found", "id": i, "items": batch})
            batch = []
        last = time.monotonic()
    while words and dq and not cancel.is_cancelled() and not trunc:
        d = dq.popleft()
        try:
            it = os.scandir(d)
        except OSError:
            continue
        with it:
            for e in it:
                if cancel.is_cancelled():
                    break
                n = e.name
                if not hidden and n.startswith("."):
                    continue
                try:
                    if e.is_dir(follow_symlinks=False) and e.path not in skip:
                        dq.append(e.path)
                except OSError:
                    pass
                nl = n.casefold()
                if all(w in nl for w in words):
                    try:
                        st = e.stat(follow_symlinks=False)
                        isd = e.is_dir()
                    except OSError:
                        continue
                    batch.append({"path": e.path, "name": n, "isDir": isd, "size": st.st_size, "mtime": int(st.st_mtime)})
                    count += 1
                    if count >= mx:
                        trunc = True
                        break
                    if time.monotonic() - last >= 0.1:
                        flush()
        if time.monotonic() - last >= 0.1:
            flush()
    flush()
    emit({"ev": "found", "id": i, "items": [], "done": True, "count": count, "truncated": trunc, "cancelled": cancel.is_cancelled()})


def h_search(m):
    i = get(m, "id", int)
    cancel = Gio.Cancellable()
    with _reg:
        prev = _search[0]
        _search[0] = (i, cancel)
        _ids[i] = cancel
    if prev:
        prev[1].cancel()

    def run():
        try:
            h_search_run(m, cancel)
        except Exception as e:
            reply_err(i, errmsg(e))
            emit({"ev": "found", "id": i, "items": [], "done": True, "count": 0})
        finally:
            with _reg:
                if _ids.get(i) is cancel:
                    _ids.pop(i, None)
                if _search[0] and _search[0][1] is cancel:
                    _search[0] = None
    submit(run)


# ---------- jobs (copy, move, trash, ...) ----------
class Job:
    def __init__(self, jid, op):
        self.id, self.op = jid, op
        self.cancel = Gio.Cancellable()
        self.cv = threading.Condition()
        self.res = None
        self.sticky = None
        self.created, self.moved, self.replaced, self.trashed, self.restored, self.errors = [], [], [], [], [], []
        self.pending = []
        self.total = self.nfiles = self.done = self.cur = self.files = 0
        self.name = ""
        self.last = 0.0

    def cancelled(self):
        return self.cancel.is_cancelled()

    def err(self, path, e):
        self.errors.append({"path": path, "msg": errmsg(e)})

    def progress(self, force=False):
        now = time.monotonic()
        if force or now - self.last >= 0.1:
            self.last = now
            d = self.done + self.cur
            emit({"ev": "job", "job": self.id, "state": "run", "done": min(d, self.total) if self.total else d, "total": self.total,
                  "files": self.files, "nfiles": self.nfiles, "name": self.name})

    def cb(self, cur, total, _data=None):
        self.cur = cur
        self.progress()

    def file_done(self, size):
        self.done += size
        self.cur = 0
        self.files += 1
        self.progress()

    def finish(self):
        emit({"ev": "job", "job": self.id, "state": "done", "created": self.created, "moved": self.moved, "replaced": self.replaced,
              "trashed": self.trashed, "restored": self.restored, "errors": self.errors, "cancelled": self.cancelled()})

    def ask(self, ev):
        with self.cv:
            self.res = None
        emit(ev)
        with self.cv:
            while self.res is None and not self.cancelled():
                self.cv.wait(0.25)
            r, self.res = self.res, None
        if r is None:
            raise Cancelled()
        return r


def run_job(j, fn, m):
    try:
        fn(j, m)
    except Exception as e:
        if not is_cancel(e):
            j.err("", e)
    finally:
        try:
            if j.pending:
                uris = find_trash_uris(j.pending)
                for o in j.pending:
                    if o in uris:
                        j.replaced.append([o, uris[o]])
                    else:
                        j.err(o, "O item substituído foi para a lixeira, mas não achei o endereço dele")
        except Exception as e:
            j.err("", e)
        j.finish()
        with _reg:
            _jobs.pop(j.id, None)


def h_job(fn):
    def h(m):
        jid = get(m, "job", int)
        j = Job(jid, m["op"])
        with _reg:
            if jid in _jobs:
                return bad(m, "Já existe uma tarefa com esse número")
            _jobs[jid] = j
        submit(run_job, j, fn, m)
    return h


def scan_size(path, cancel):
    size = files = 0
    stack = [path]
    while stack:
        if cancel.is_cancelled():
            raise Cancelled()
        d = stack.pop()
        try:
            st = os.lstat(d)
            if not stat.S_ISDIR(st.st_mode):
                size += st.st_size
                files += 1
                continue
            with os.scandir(d) as it:
                for e in it:
                    stack.append(e.path)
        except OSError:
            pass
    return size, files


def copy_node(j, src, dst):
    # copia recursiva sem seguir links; erros de filhos entram em j.errors e a copia segue
    if j.cancelled():
        raise Cancelled()
    sf, df = Gio.File.new_for_path(src), Gio.File.new_for_path(dst)
    st = os.lstat(src)
    j.name = os.path.basename(src)
    if stat.S_ISDIR(st.st_mode):
        df.make_directory(j.cancel)
        for n in sorted(os.listdir(src)):
            try:
                copy_node(j, os.path.join(src, n), os.path.join(dst, n))
            except Exception as e:
                if is_cancel(e):
                    raise Cancelled()
                j.err(os.path.join(src, n), e)
        try:
            sf.copy_attributes(df, Gio.FileCopyFlags.ALL_METADATA, j.cancel)
        except GLib.Error:
            pass
    else:
        try:
            sf.copy(df, CPFLAGS, j.cancel, j.cb, None)
        except GLib.Error as e:
            # o Gio deixa o arquivo parcial no destino. Ele foi criado por esta copia (sem OVERWRITE o Gio recusa destino
            # existente com EXISTS antes de escrever), entao apagar o pedaco incompleto nao toca em nada do usuario
            if (is_cancel(e) or e.matches(Gio.io_error_quark(), IOE.NO_SPACE)) and os.path.lexists(dst):
                try:
                    df.delete(None)
                except GLib.Error:
                    j.err(dst, "A cópia ficou incompleta")
            raise
        j.file_done(st.st_size)


def move_node(j, src, dst, prep):
    sf, df = Gio.File.new_for_path(src), Gio.File.new_for_path(dst)
    try:
        sf.move(df, CPFLAGS, j.cancel, j.cb, None)
        j.moved.append([src, dst])
        j.done += prep[0]
        j.files += prep[1]
        j.cur = 0
        j.progress()
        return
    except GLib.Error as e:
        if not (e.matches(Gio.io_error_quark(), IOE.WOULD_RECURSE) or e.matches(Gio.io_error_quark(), IOE.NOT_SUPPORTED)):
            raise
    # entre sistemas de arquivos: copia por dentro e manda a origem para a lixeira (nunca apaga)
    n0 = len(j.errors)
    copy_node(j, src, dst)
    if len(j.errors) > n0:
        j.created.append(dst)
        j.err(src, "Copiado com erros; a origem foi mantida")
        return
    try:
        sf.trash(j.cancel)
        j.moved.append([src, dst])
    except GLib.Error as e:
        if is_cancel(e):
            raise
        j.created.append(dst)
        j.err(src, "Copiado; a origem ficou porque este local não tem lixeira" if trash_msg(e) == "Este local não tem lixeira"
              else "Copiado; a origem ficou: " + errmsg(e))


def conflict(j, src, dst, isdir):
    if j.sticky:
        return j.sticky
    sst, dstt = os.lstat(src), os.lstat(dst)
    act, allf = j.ask({"ev": "conflict", "job": j.id, "src": src, "dst": dst, "srcSize": sst.st_size, "srcMtime": int(sst.st_mtime),
                       "dstSize": dstt.st_size, "dstMtime": int(dstt.st_mtime), "isDir": isdir})
    if allf:
        j.sticky = act
    return act


def run_copymove(j, m):
    move = m["op"] == "move"
    srcs = [norm(s) for s in get_list(m, "srcs")]
    dest = norm(get(m, "dest", str))
    emit({"ev": "job", "job": j.id, "state": "prep"})
    if not os.path.isdir(dest):
        for s in srcs:
            j.err(s, "A pasta de destino não existe")
        return
    ddev = os.stat(dest).st_dev
    prep = []
    for s in srcs:
        try:
            st = os.lstat(s)
            if stat.S_ISDIR(st.st_mode) and not (move and st.st_dev == ddev):
                prep.append(scan_size(s, j.cancel))
            else:
                prep.append((st.st_size, 1))
        except OSError:
            prep.append((0, 1))
    j.total, j.nfiles = sum(p[0] for p in prep), sum(p[1] for p in prep)
    j.progress(True)
    for s, pr in zip(srcs, prep):
        if j.cancelled():
            break
        name = os.path.basename(s)
        try:
            if not name:
                raise ValueError("raiz")
            st = os.lstat(s)
            isdir = stat.S_ISDIR(st.st_mode)
            j.name = name
            if samedir(os.path.dirname(s), dest):
                if move:
                    j.done += pr[0]
                    j.files += pr[1]
                    continue
                dst = free_name(dest, name, isdir, fmt_copy, 1, r" \(cópia(?: \d+)?\)$")
            else:
                if isdir and inside(dest, s):
                    j.err(s, "Não dá para colocar uma pasta dentro dela mesma")
                    continue
                dst = os.path.join(dest, name)
                if os.path.lexists(dst):
                    act = conflict(j, s, dst, isdir)
                    if act == "skip":
                        j.done += pr[0]
                        j.files += pr[1]
                        continue
                    if act == "keep":
                        dst = free_name(dest, name, isdir, lambda b, n: "%s (%d)" % (b, n), 2, r" \(\d+\)$")
                    else:
                        if inside(s, dst):
                            j.err(s, "Não dá para substituir uma pasta que contém o item de origem")
                            continue
                        try:
                            Gio.File.new_for_path(dst).trash(j.cancel)
                        except GLib.Error as e:
                            if is_cancel(e):
                                raise
                            j.err(dst, "Não substituído: " + trash_msg(e)[0].lower() + trash_msg(e)[1:])
                            continue
                        j.pending.append(dst)
            if move:
                move_node(j, s, dst, pr)
            else:
                try:
                    copy_node(j, s, dst)
                finally:
                    if os.path.lexists(dst):
                        j.created.append(dst)
        except Exception as e:
            if is_cancel(e):
                break
            j.err(s, e)
    j.progress(True)


def run_trash(j, m):
    paths = [norm(p) for p in get_list(m, "paths")]
    j.nfiles = j.total = len(paths)
    ok = []
    for p in paths:
        if j.cancelled():
            break
        j.name = os.path.basename(p)
        try:
            Gio.File.new_for_path(p).trash(j.cancel)
            ok.append(p)
        except GLib.Error as e:
            if is_cancel(e):
                break
            j.err(p, trash_msg(e))
        j.files += 1
        j.done = j.files
        j.progress()
    if ok:
        uris = find_trash_uris(ok)
        for p in ok:
            if p in uris:
                j.trashed.append([p, uris[p]])
            else:
                j.err(p, "Foi para a lixeira, mas não achei o endereço dela")


def run_restore(j, m):
    items = get(m, "items", list)
    j.nfiles = j.total = len(items)
    for it in items:
        if j.cancelled():
            break
        try:
            orig, uri = it[0], it[1]
            if not (isinstance(orig, str) and isinstance(uri, str) and uri.startswith(TRASH)):
                raise ValueError("item")
            orig = norm(orig)
            j.name = os.path.basename(orig)
            if os.path.lexists(orig):
                j.err(orig, "Já existe um item no local original")
                continue
            os.makedirs(os.path.dirname(orig), exist_ok=True)
            Gio.File.new_for_uri(uri).move(Gio.File.new_for_path(orig), CPFLAGS, j.cancel, None, None)
            j.restored.append(orig)
        except Exception as e:
            if is_cancel(e):
                break
            j.err(it[0] if isinstance(it, list) and it and isinstance(it[0], str) else "", e)
        j.files += 1
        j.done = j.files
        j.progress()


def run_rename(j, m):
    p = norm(get(m, "path", str))
    name = get(m, "name", str)
    if not name.strip():
        raise UserErr("O nome não pode ficar vazio")
    if "/" in name or "\0" in name or name in (".", ".."):
        raise UserErr("Nome inválido")
    new = os.path.join(os.path.dirname(p), name)
    if new == p:
        return
    if os.path.lexists(new):
        raise UserErr("Já existe um item com esse nome")
    f = Gio.File.new_for_path(p).set_display_name(name, j.cancel)
    j.moved.append([p, f.get_path() or new])


def run_new(j, m):
    d = norm(get(m, "dir", str))
    name = get(m, "name", str, "Novo")
    if not name.strip() or "/" in name or "\0" in name:
        raise UserErr("Nome inválido")
    mk = m["op"] == "mkdir"
    for _ in range(50):
        p = os.path.join(d, name) if not os.path.lexists(os.path.join(d, name)) else free_name(d, name, mk, lambda b, n: "%s %d" % (b, n))
        f = Gio.File.new_for_path(p)
        try:
            if mk:
                f.make_directory(j.cancel)
            else:
                f.create(Gio.FileCreateFlags.NONE, j.cancel).close(None)
            j.created.append(p)
            return
        except GLib.Error as e:
            if not e.matches(Gio.io_error_quark(), IOE.EXISTS):
                raise
    raise UserErr("Já existe um item com esse nome")


def trash_delete(f, cancel):
    # so e chamado com URIs trash:///; o gvfs apaga o item do topo por inteiro (dentro dele nao deixa mexer)
    f.delete(cancel)


def run_delete(j, m):
    uris = get_list(m, "uris")
    j.nfiles = j.total = len(uris)
    for u in uris:
        if j.cancelled():
            break
        j.name = u.rsplit("/", 1)[-1]
        try:
            if not u.startswith(TRASH) or len(u) <= len(TRASH) or "/../" in u or u.endswith("/.."):
                raise UserErr("Só dá para apagar de vez itens da lixeira")
            trash_delete(Gio.File.new_for_uri(u), j.cancel)
        except Exception as e:
            if is_cancel(e):
                break
            j.err(u, e)
        j.files += 1
        j.done = j.files
        j.progress()


def run_emptytrash(j, m):
    t = Gio.File.new_for_uri(TRASH)
    names = [i.get_name() for i in t.enumerate_children("standard::name", NOFOLLOW, j.cancel)]
    j.nfiles = j.total = len(names)
    for n in names:
        if j.cancelled():
            break
        j.name = n
        try:
            trash_delete(t.get_child(n), j.cancel)
        except Exception as e:
            if is_cancel(e):
                break
            j.err(TRASH + n, e)
        j.files += 1
        j.done = j.files
        j.progress()


# ---------- dispositivos ----------
_vm = [None]
_dev_timer = [0]
_dev_last = [None]


def vkey(v):
    return v.get_uuid() or v.get_identifier("unix-device") or v.get_name()


def mkey(mt):
    return mt.get_uuid() or mt.get_name()


def rootpath(mt):
    if mt is None:
        return ""
    r = mt.get_root()
    return (r.get_path() or "") if r else ""


def collect_devices():
    vm = _vm[0]
    out = []
    for v in vm.get_volumes():
        mt, dr = v.get_mount(), v.get_drive()
        eject = bool(v.can_eject() or (mt and mt.can_eject()) or (dr and (dr.can_eject() or dr.can_stop())))
        out.append({"key": vkey(v), "name": v.get_name(), "icons": icon_names(v.get_icon()), "mounted": mt is not None,
                    "path": rootpath(mt), "canMount": bool(v.can_mount() and mt is None), "canUnmount": bool(mt and mt.can_unmount()),
                    "canEject": eject, "removable": bool(dr and (dr.is_removable() or dr.is_media_removable())),
                    "dev": v.get_identifier("unix-device") or ""})
    for mt in vm.get_mounts():
        if mt.get_volume() is None and not mt.is_shadowed():
            dr = mt.get_drive()
            out.append({"key": mkey(mt), "name": mt.get_name(), "icons": icon_names(mt.get_icon()), "mounted": True,
                        "path": rootpath(mt), "canMount": False, "canUnmount": bool(mt.can_unmount()),
                        "canEject": bool(mt.can_eject()), "removable": bool(dr and dr.is_removable()), "dev": ""})
    return out


def send_devices(force=False):
    _dev_timer[0] = 0
    try:
        lst = collect_devices()
    except Exception:
        return False
    s = json.dumps(lst, sort_keys=True)
    if force or s != _dev_last[0]:
        _dev_last[0] = s
        emit({"ev": "devices", "list": lst})
    return False


def dev_changed(*_a):
    if not _dev_timer[0]:
        _dev_timer[0] = GLib.timeout_add(300, send_devices)


def find_dev(key):
    vm = _vm[0]
    for v in vm.get_volumes():
        if vkey(v) == key:
            return v, v.get_mount()
    for mt in vm.get_mounts():
        if mt.get_volume() is None and mkey(mt) == key:
            return None, mt
    return None, None


class _Op:
    # MountOperation sem interacao: senha ou pergunta = aborta
    def __init__(self):
        self.op = Gio.MountOperation()
        self.needs_pw = self.busy = False
        self.op.connect("ask-password", self.on_pw)
        self.op.connect("ask-question", lambda o, msg, ch: o.reply(Gio.MountOperationResult.ABORTED))
        self.op.connect("show-processes", self.on_busy)

    def on_pw(self, o, *a):
        self.needs_pw = True
        o.reply(Gio.MountOperationResult.ABORTED)

    def on_busy(self, o, *a):
        self.busy = True
        o.reply(Gio.MountOperationResult.ABORTED)


def dev_error(i, e, op=None):
    if op is not None and op.needs_pw:
        return reply_err(i, "Este volume pede senha (criptografado); abra no Thunar")
    if op is not None and op.busy:
        return reply_err(i, "Em uso por outro programa")
    reply_err(i, errmsg(e))


def h_mount(m):
    i, key = get(m, "id", int), get(m, "key", str)
    v, mt = find_dev(key)
    if v is None and mt is None:
        return reply_err(i, "Dispositivo não encontrado")
    if mt is not None:
        return reply(i, path=rootpath(mt))
    if not v.can_mount():
        return reply_err(i, "Não dá para montar este volume")
    op = _Op()

    def done(src, res, _d=None):
        try:
            src.mount_finish(res)
        except GLib.Error as e:
            if e.matches(Gio.io_error_quark(), IOE.ALREADY_MOUNTED) and src.get_mount():
                return reply(i, path=rootpath(src.get_mount()))
            return dev_error(i, e, op)
        reply(i, path=rootpath(src.get_mount()))
    v.mount(Gio.MountMountFlags.NONE, op.op, None, done, None)


def h_unmount(m):
    i, key = get(m, "id", int), get(m, "key", str)
    v, mt = find_dev(key)
    if v is None and mt is None:
        return reply_err(i, "Dispositivo não encontrado")
    if mt is None:
        return reply_err(i, "Não está montado")
    if not mt.can_unmount():
        return reply_err(i, "Não dá para desmontar este volume")
    op = _Op()

    def done(src, res, _d=None):
        try:
            src.unmount_with_operation_finish(res)
        except GLib.Error as e:
            return dev_error(i, e, op)
        reply(i, ok=True)
    mt.unmount_with_operation(Gio.MountUnmountFlags.NONE, op.op, None, done, None)


def h_eject(m):
    i, key = get(m, "id", int), get(m, "key", str)
    v, mt = find_dev(key)
    if v is None and mt is None:
        return reply_err(i, "Dispositivo não encontrado")
    dr = v.get_drive() if v else mt.get_drive()
    op = _Op()

    def done_with(finish):
        def done(src, res, _d=None):
            try:
                getattr(src, finish)(res)
            except GLib.Error as e:
                return dev_error(i, e, op)
            reply(i, ok=True)
        return done
    fl = Gio.MountUnmountFlags.NONE
    if dr is not None and dr.is_removable() and dr.can_eject():
        return dr.eject_with_operation(fl, op.op, None, done_with("eject_with_operation_finish"), None)
    if v is not None and v.can_eject():
        return v.eject_with_operation(fl, op.op, None, done_with("eject_with_operation_finish"), None)
    if mt is not None and mt.can_eject():
        return mt.eject_with_operation(fl, op.op, None, done_with("eject_with_operation_finish"), None)
    if dr is not None and dr.can_eject():
        return dr.eject_with_operation(fl, op.op, None, done_with("eject_with_operation_finish"), None)
    if mt is not None and mt.can_unmount():
        return mt.unmount_with_operation(fl, op.op, None, done_with("unmount_with_operation_finish"), None)
    if dr is not None and dr.can_stop():
        return dr.stop(fl, op.op, None, done_with("stop_finish"), None)
    reply_err(i, "Não dá para ejetar este volume")


# ---------- cancelar / resolver ----------
def h_cancel(m):
    with _reg:
        c = _ids.get(m.get("id")) if isinstance(m.get("id"), int) else None
        j = _jobs.get(m.get("job")) if isinstance(m.get("job"), int) else None
    if c:
        c.cancel()
    if j:
        j.cancel.cancel()
        with j.cv:
            j.cv.notify_all()


def h_resolve(m):
    with _reg:
        j = _jobs.get(m.get("job"))
    if not j:
        return
    act = m.get("action")
    if act not in ("replace", "keep", "skip"):
        act = "skip"
    with j.cv:
        j.res = (act, bool(m.get("all")))
        j.cv.notify_all()


def idh(fn):
    def h(m):
        get(m, "id", int)
        submit(run_id, fn, m)
    return h


HANDLERS = {
    "openNative": idh(h_open_native), "setDefault": idh(h_set_default),
    "thumb": h_thumb, "unthumb": h_unthumb,
    "info": idh(h_info), "apps": idh(h_apps), "du": idh(h_du), "fs": idh(h_fs), "read": idh(h_read), "trashlist": idh(h_trashlist), "colors": idh(h_colors), "execs": idh(h_execs), "chmod": idh(h_chmod), "setcolor": idh(h_setcolor),
    "search": h_search, "cancel": h_cancel, "resolve": h_resolve,
    "copy": h_job(run_copymove), "move": h_job(run_copymove), "trash": h_job(run_trash), "restore": h_job(run_restore),
    "rename": h_job(run_rename), "mkdir": h_job(run_new), "touch": h_job(run_new), "delete": h_job(run_delete),
    "emptytrash": h_job(run_emptytrash),
    "mount": h_mount, "unmount": h_unmount, "eject": h_eject,
}


def dispatch(m):
    try:
        h = HANDLERS.get(m.get("op"))
        if h is None:
            bad(m, "Operação desconhecida")
        else:
            h(m)
    except Exception as e:
        bad(m, errmsg(e))
    return False


def read_stdin(loop):
    try:
        for raw in sys.stdin.buffer:
            try:
                m = json.loads(raw.decode("utf-8", "replace"))
            except ValueError:
                emit({"ev": "error", "msg": "Pedido inválido"})
                continue
            if not isinstance(m, dict):
                emit({"ev": "error", "msg": "Pedido inválido"})
                continue
            GLib.idle_add(dispatch, m)
    except Exception:
        pass
    GLib.idle_add(shutdown, loop)


def shutdown(loop):
    with _reg:
        cs = list(_ids.values()) + [j.cancel for j in _jobs.values()]
        js = list(_jobs.values())
    for c in cs:
        c.cancel()
    for j in js:
        with j.cv:
            j.cv.notify_all()
    with tq.cv:
        tq.stop = True
        tq.q.clear()
        tq.cv.notify_all()
    loop.quit()
    return False


def main():
    loop = GLib.MainLoop()
    _vm[0] = Gio.VolumeMonitor.get()
    for s in ("volume-added", "volume-removed", "volume-changed", "mount-added", "mount-removed", "mount-changed",
              "drive-connected", "drive-disconnected", "drive-changed"):
        _vm[0].connect(s, dev_changed)
    GLib.idle_add(send_devices, True)
    threading.Thread(target=read_stdin, args=(loop,), daemon=True).start()
    loop.run()
    pool.shutdown(wait=False, cancel_futures=True)
    t0 = time.monotonic()
    while _active[0] > 0 and time.monotonic() - t0 < 2:
        time.sleep(0.05)
    os._exit(0)


if __name__ == "__main__":
    main()
