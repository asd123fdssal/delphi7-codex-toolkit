"""Windows local path checks. Identity evidence, not an access sandbox."""
import ctypes as c
from ctypes import wintypes as w
import hashlib
import msvcrt
import os
from pathlib import Path
import re
from threading import Event

kernel = c.WinDLL("kernel32", use_last_error=True)


def _api(name, result, *args):
    f = getattr(kernel, name)
    f.argtypes, f.restype = args, result
    return f


_open = _api("CreateFileW", w.HANDLE, w.LPCWSTR, w.DWORD, w.DWORD, c.c_void_p,
             w.DWORD, w.DWORD, w.HANDLE)
_close = _api("CloseHandle", w.BOOL, w.HANDLE)
_final = _api("GetFinalPathNameByHandleW", w.DWORD, w.HANDLE, w.LPWSTR, w.DWORD, w.DWORD)
_info = _api("GetFileInformationByHandleEx", w.BOOL, w.HANDLE, c.c_int, c.c_void_p, w.DWORD)
_device = _api("QueryDosDeviceW", w.DWORD, w.LPCWSTR, w.LPWSTR, w.DWORD)
_drive = _api("GetDriveTypeW", w.UINT, w.LPCWSTR)


class Rejected(ValueError):
    """Messages must be fixed codes. Never include source text or OS diagnostics."""


def check(condition, code):
    if not condition:
        raise Rejected(code)


def local(value):
    check(type(value) is str and re.fullmatch(r"[A-Za-z]:\\.+", value), "absoluteLocalPathRequired")
    check(len(value) <= 240, "longPath")
    for part in value[3:].split("\\"):
        check(part and part[-1] not in ". " and not os.path.isreserved(part)
              and not re.search(r"[~;]|[\x00-\x1f]", part), "ambiguousPath")
    path = Path(value)
    dev = c.create_unicode_buffer(1024)
    check(_device(path.drive, dev, len(dev)) and dev.value.startswith("\\Device\\HarddiskVolume")
          and _drive(path.anchor) == 3, "fixedNonAliasVolumeRequired")
    return path


def child(root, relative):
    check(type(relative) is str and not os.path.splitdrive(relative)[0] and
          not relative.startswith(("/", "\\")), "relativeRequired")
    return local(str(root) + "\\" + relative)


def _metadata(handle, kind):
    buf = (c.c_ubyte * (24 if kind in (1, 18) else 8))()
    if not _info(handle, kind, buf, len(buf)):
        raise c.WinError(c.get_last_error())
    return bytes(buf)


class ReadBudget:
    per_file = 128 << 20
    total = 512 << 20

    def __init__(self, cancel=None):
        self.cancel = cancel or Event()
        self.remaining = self.total

    def poll(self):
        check(not self.cancel.is_set(), "inspectionCancelled")

    def hash(self, stream, size):
        check(size <= self.per_file, "fileTooLarge")
        check(size <= self.remaining, "totalReadLimit")
        self.remaining -= size
        digest = hashlib.sha256()
        while size:
            self.poll()
            chunk = stream.read(min(size, 256 << 10))
            check(chunk, "fileChanged")
            digest.update(chunk)
            size -= len(chunk)
        check(not stream.read(1), "fileChanged")
        return digest.hexdigest()


def evidence(path, folder=False, *, budget=None):
    """Check every component without following reparse points. Hash on the verified handle."""
    path = local(str(path))
    budget = budget or ReadBudget()
    for node in [*reversed(path.parents[:-1]), path]:
        budget.poll()
        directory = folder or node != path
        # OPEN_EXISTING, OPEN_REPARSE_POINT, BACKUP_SEMANTICS. No write/delete share on files.
        handle = _open(str(node), 0x80 if directory else 0x80000000,
                       7 if directory else 1, None, 3, 0x02200000, None)
        if handle == c.c_void_p(-1).value:
            raise c.WinError(c.get_last_error())
        try:
            attrs = int.from_bytes(_metadata(handle, 9)[:4], "little")
            check(not attrs & 0x400 and bool(attrs & 0x10) == directory, "linkedOrWrongType")
            name = c.create_unicode_buffer(32768)
            check(0 < _final(handle, name, len(name), 0) < len(name)
                  and name.value == "\\\\?\\" + str(node), "nonCanonicalPhysicalPath")
            if node != path:
                continue
            ident = _metadata(handle, 18)  # FILE_ID_INFO, volume serial + 128-bit file ID
            check(any(ident[8:]), "missingFileId")
            item = {"path": str(path), "volumeFileId": ident.hex()}
            if not directory:
                check(int.from_bytes(_metadata(handle, 1)[16:20], "little") == 1, "multipleLinks")
                fd = msvcrt.open_osfhandle(handle, os.O_RDONLY | os.O_BINARY)
                handle = None
                with os.fdopen(fd, "rb") as stream:
                    item["length"] = os.fstat(fd).st_size
                    item["sha256"] = budget.hash(stream, item["length"])
            return item
        finally:
            if handle is not None:
                _close(handle)
