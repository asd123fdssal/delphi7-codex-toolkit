"""Bounded byte pipes + existing Windows Job lifecycle; not file isolation.

Private MCP transport candidate. Reuses the atomic JOB_LIST/HANDLE_LIST launch
from the repository's test_launch.py. No command parsing, shell or tool registry.
"""
from contextlib import ExitStack
import ctypes as c
from ctypes import wintypes as w
import msvcrt
import os
import subprocess
from threading import Event, Lock, Thread
from time import monotonic

from .d7_job import Job
from .d7_paths import _api, _close, check, evidence, local


class Startup(c.Structure):
    _fields_ = [("cb", w.DWORD), ("reserved", w.LPWSTR * 3), ("fields", w.DWORD * 7),
                ("flags", w.DWORD), ("show", w.WORD), ("size", w.WORD), ("reserved2", c.c_void_p),
                ("stdin", w.HANDLE), ("stdout", w.HANDLE), ("stderr", w.HANDLE),
                ("attributes", c.c_void_p)]


class Info(c.Structure):
    _fields_ = [("proc", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]


_init = _api("InitializeProcThreadAttributeList", w.BOOL, c.c_void_p, w.DWORD, w.DWORD, c.POINTER(c.c_size_t))
_update = _api("UpdateProcThreadAttribute", w.BOOL, c.c_void_p, w.DWORD, c.c_size_t, c.c_void_p,
               c.c_size_t, c.c_void_p, c.c_void_p)
_destroy = _api("DeleteProcThreadAttributeList", None, c.c_void_p)
_start = _api("CreateProcessW", w.BOOL, w.LPCWSTR, w.LPWSTR, c.c_void_p, c.c_void_p, w.BOOL,
              w.DWORD, c.c_void_p, w.LPCWSTR, c.POINTER(Startup), c.POINTER(Info))
_spawn_lock = Lock()  # Only this adapter's handle-inheritance interval is serialized.


def _spawn(job, argv, cwd, env, streams):
    startup = Startup(cb=c.sizeof(Startup), flags=0x100)
    handles = (w.HANDLE * 3)(*[msvcrt.get_osfhandle(s.fileno()) for s in streams])
    startup.stdin, startup.stdout, startup.stderr = handles
    jobs = (w.HANDLE * 1)(job.handle)
    size = c.c_size_t()
    _init(None, 2, 0, c.byref(size))
    arena = c.create_string_buffer(size.value)
    check(_init(arena, 2, 0, c.byref(size)), "initFailed")
    startup.attributes = c.addressof(arena)
    info = Info()
    failure = None
    cleanup = []
    try:
        with _spawn_lock:
            try:
                for handle in handles:
                    os.set_handle_inheritable(handle, True)
                for attr, values in [(0x2000D, jobs), (0x20002, handles)]:
                    if not _update(arena, 0, attr, values, c.sizeof(values), None, None):
                        raise c.WinError(c.get_last_error())
                block = c.create_unicode_buffer(''.join(k + '=' + env[k] + '\0' for k in sorted(env)) + '\0')
                command = c.create_unicode_buffer(subprocess.list2cmdline(argv))
                if not _start(argv[0], command, None, None, True, 0x08080400,
                              block, str(cwd), c.byref(startup), c.byref(info)):
                    raise c.WinError(c.get_last_error())
                if not _close(info.thread):
                    raise c.WinError(c.get_last_error())
                info.thread = None
            except Exception as exc:
                failure = exc
            finally:
                for handle in handles:
                    try:
                        os.set_handle_inheritable(handle, False)
                    except Exception as exc:
                        cleanup.append(exc)
    finally:
        _destroy(arena)
    if failure is None and cleanup:
        failure = cleanup[0]
    if failure is not None:
        if info.proc:
            if not _close(info.proc):
                cleanup.append(c.WinError(c.get_last_error()))
            failure.process_created = True
        failure.cleanup_errors = [dict(type=type(e).__name__, message=str(e)) for e in cleanup]
        raise failure
    return info


class _Pipe:
    def __init__(self, stream, cap, stop):
        self.stream, self.cap, self.stop = stream, cap, stop
        self.data = bytearray()
        self.observed = 0
        self.error = None
        self.overflow = False
        self.started = False
        self.thread = Thread(target=self.read, daemon=True)

    def read(self):
        try:
            while True:
                chunk = self.stream.read(65536)
                if not chunk:
                    break
                self.observed += len(chunk)
                self.data.extend(chunk[:max(0, self.cap - len(self.data))])
                if self.observed > self.cap:
                    self.overflow = True
                    self.stop.set()
        except Exception as exc:
            self.error = {"type": type(exc).__name__, "message": str(exc)}
            self.stop.set()
        finally:
            self.stream.close()


def run_bounded(argv, cwd, env, timeout, *, cap=4 << 20, cancel=None):
    """Host-only primitive; argv/scope/approval must be fixed before calling.

    This is not an authorization API. Public file-build entry remains blocked.
    No clean-up of child-produced files or automatic retries occurs here.
    """
    check(type(argv) in (tuple, list) and argv and
          all(type(a) is str and '\0' not in a for a in argv), "invalidArgv")
    evidence(local(argv[0]))
    evidence(local(str(cwd)), True)
    check(type(timeout) is int and 1 <= timeout <= 300 and
          type(cap) is int and 1 <= cap <= 4 << 20, "invalidLimits")
    check(type(env) is dict and env and all(type(k) is str and type(v) is str and
          k and '=' not in k and '\0' not in k + v for k, v in env.items()), "invalidEnvironment")
    stop = Event()
    readers = []
    receipt = {"exitCode": None, "termination": "notStarted", "firstError": None,
               "activeProcesses": None, "totalProcesses": None, "started": False}
    try:
        with Job() as job, ExitStack() as stack:
            stdin = stack.enter_context(open(os.devnull, 'rb'))
            writers = []
            for _ in range(2):
                rd, wr = os.pipe()
                reader = _Pipe(os.fdopen(rd, 'rb', buffering=0), cap, stop)
                readers.append(reader)
                writers.append(stack.enter_context(os.fdopen(wr, 'wb', buffering=0)))
                reader.thread.start()
                reader.started = True
            info = _spawn(job, argv, cwd, env, (stdin, *writers))
            receipt["started"] = True
            for stream in writers:
                stream.close()
            try:
                receipt.update(job.collect(info.proc, info.pid, monotonic() + timeout,
                                           cancel or Event(), stop.is_set))
                if receipt.get('terminationError'):
                    receipt['firstError'] = {'type': 'JobObservationError', 'message': receipt['terminationError']}
            finally:
                _close(info.proc)
    except Exception as exc:
        origin, later, seen = exc, [], set()
        while origin.__context__ is not None and id(origin) not in seen:
            seen.add(id(origin))
            later.append(dict(type=type(origin).__name__, message=str(origin)))
            origin = origin.__context__
        receipt['started'] = receipt['started'] or getattr(origin, 'process_created', False)
        error = {"type": type(origin).__name__, "message": str(origin),
                 "winerror": getattr(origin, 'winerror', None)}
        cleanup = receipt.setdefault('cleanupErrors', [])
        if receipt["firstError"] is None:
            receipt["firstError"] = error
        else:
            cleanup.append(error)
        cleanup.extend(getattr(origin, 'cleanup_errors', []))
        cleanup.extend(later)
        if receipt["started"]:
            receipt["termination"] = "terminationUnknown"
    for name, reader in zip(('stdout', 'stderr'), readers):
        done = False
        try:
            if reader.started:
                reader.thread.join(2)
                done = not reader.thread.is_alive()
            else:
                reader.stream.close()
        except Exception as exc:
            receipt.setdefault('cleanupErrors', []).append(dict(type=type(exc).__name__, message=str(exc)))
        receipt[name] = bytes(reader.data) if done else None
        receipt[name + 'Capture'] = {"ended": done, "observedBytes": reader.observed,
                                     "retainedBytes": len(reader.data), "truncated": reader.overflow,
                                     "error": reader.error}
        if not done or reader.error or reader.overflow:
            if receipt["firstError"] is None:
                receipt["firstError"] = reader.error or {"type": "CaptureFailure", "message": name + ' incomplete/overflow'}
            if receipt["termination"] == 'exited':
                receipt["termination"] = 'logOverflow' if reader.overflow else 'captureIncomplete'
    for name in ('stdout', 'stderr'):
        receipt.setdefault(name, None)
    return receipt
