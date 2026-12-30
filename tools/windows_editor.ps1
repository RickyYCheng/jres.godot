# Run the actual Godot editor on a separate, never-activated Windows desktop.
# The editor test drives its own controls through Godot's internal viewport.
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Log,
    [Parameter(Mandatory)][string]$Mode
)

$ErrorActionPreference = 'Stop'
if (-not ('JResEditorProcess' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

public static class JResEditorProcess {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Startup {
        internal int cb;
        internal string reserved, desktop, title;
        internal int x, y, width, height, countX, countY, fill, flags;
        internal short show, reserved2;
        internal IntPtr data, stdin, stdout, stderr;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct Info {
        internal IntPtr process, thread;
        internal int pid, tid;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr attributes);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr p, IntPtr t, bool inherit,
        uint flags, IntPtr environment, string cwd, ref Startup startup, out Info info);
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr handle, uint timeout);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr handle, out int code);
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr handle, int code);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);

    public static int Run(string app, string args, string project) {
        string name = "JResTest" + Guid.NewGuid().ToString("N");
        IntPtr desktop = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
        if (desktop == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
        try {
            var startup = new Startup { cb = Marshal.SizeOf(typeof(Startup)), desktop = name };
            Info info;
            var cmd = new StringBuilder("\"" + app + "\" " + args);
            if (!CreateProcess(app, cmd, IntPtr.Zero, IntPtr.Zero, false,
                    0x08000000, IntPtr.Zero, project, ref startup, out info))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            try {
                if (WaitForSingleObject(info.process, 90000) != 0) {
                    TerminateProcess(info.process, 124);
                    throw new TimeoutException("Godot editor test did not exit.");
                }
                int code;
                if (!GetExitCodeProcess(info.process, out code)) throw new Win32Exception();
                return code;
            } finally {
                CloseHandle(info.thread);
                CloseHandle(info.process);
            }
        } finally { CloseDesktop(desktop); }
    }
}
"@
}
if ($Mode -notmatch '^[a-zA-Z0-9_-]+$') { throw 'Invalid editor case' }
$parameters = '--editor --single-window --rendering-method gl_compatibility --resolution 1600x1000 --language en --quit-after 480 --log-file "' + $Log + '" -- --jres-ui ' + $Mode
$code = [JResEditorProcess]::Run($Godot, $parameters, $Project)
if ($code -ne 0) { throw "Editor returned $code" }
