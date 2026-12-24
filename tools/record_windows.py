"""Launch a Windows game on a private desktop without switching the input desktop."""
import ctypes as ct
from ctypes import wintypes as wt
import subprocess
import uuid


class StartupInfo(ct.Structure):
    _fields_ = [
        ("cb", wt.DWORD), ("reserved", wt.LPWSTR), ("desktop", wt.LPWSTR),
        ("title", wt.LPWSTR), ("options", wt.DWORD * 8),
        ("show", wt.WORD), ("reserved_size", wt.WORD), ("reserved_data", ct.c_void_p),
        ("stdin", wt.HANDLE), ("stdout", wt.HANDLE), ("stderr", wt.HANDLE),
    ]


class ProcessInfo(ct.Structure):
    _fields_ = [("process", wt.HANDLE), ("thread", wt.HANDLE),
                ("pid", wt.DWORD), ("tid", wt.DWORD)]


def run_hidden(command, timeout):
    user = ct.WinDLL("user32", use_last_error=True)
    kernel = ct.WinDLL("kernel32", use_last_error=True)
    user.CreateDesktopW.restype = wt.HANDLE
    name = "TacticsRecording-" + uuid.uuid4().hex
    # STARTUPINFO.lpDesktop is not exposed by Python's subprocess.STARTUPINFO.
    # Only the child attaches to this desktop. Never call SwitchDesktop.
    desktop_createwindow = 0x0002
    desktop = user.CreateDesktopW(name, None, None, 0, desktop_createwindow, None)
    if not desktop:
        raise ct.WinError(ct.get_last_error())
    info = ProcessInfo()
    try:
        startup = StartupInfo(cb=ct.sizeof(StartupInfo), desktop=name)
        line = ct.create_unicode_buffer(subprocess.list2cmdline(command))
        if not kernel.CreateProcessW(command[0], line, None, None, False,
                                     subprocess.CREATE_NO_WINDOW, None, None,
                                     ct.byref(startup), ct.byref(info)):
            raise ct.WinError(ct.get_last_error())
        kernel.CloseHandle(wt.HANDLE(info.thread))
        process = wt.HANDLE(info.process)
        try:
            status = kernel.WaitForSingleObject(process, int(timeout * 1000))
            if status == 258:  # WAIT_TIMEOUT
                raise subprocess.TimeoutExpired(command, timeout)
            if status != 0:
                raise ct.WinError(ct.get_last_error())
        except BaseException:
            kernel.TerminateProcess(process, 1)
            kernel.WaitForSingleObject(process, 5000)
            raise
        code = wt.DWORD()
        if not kernel.GetExitCodeProcess(process, ct.byref(code)):
            raise ct.WinError(ct.get_last_error())
        if code.value:
            raise subprocess.CalledProcessError(code.value, command)
    finally:
        if info.process:
            kernel.CloseHandle(wt.HANDLE(info.process))
        user.CloseDesktop(wt.HANDLE(desktop))
