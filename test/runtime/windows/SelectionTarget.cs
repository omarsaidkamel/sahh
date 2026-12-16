using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

// A real Windows EDIT control in an independent process from Sahh. Its message
// loop remains live while Sahh copies/replaces selected text through hotkeys.
public static class SelectionTarget {
    private static IntPtr window;
    private static IntPtr edit;
    private static uint threadId;
    private static Thread thread;
    private static Exception failure;
    private static readonly ManualResetEventSlim ready = new ManualResetEventSlim();

    [StructLayout(LayoutKind.Sequential)] private struct Point { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] private struct Message {
        public IntPtr Window;
        public uint Id;
        public UIntPtr WParam;
        public IntPtr LParam;
        public uint Time;
        public Point Position;
        public uint Private;
    }
    [DllImport("kernel32.dll")] private static extern uint GetCurrentThreadId();
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr GetModuleHandle(string name);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr CreateWindowEx(uint extended, string type, string title, uint style, int x, int y, int width, int height, IntPtr parent, IntPtr menu, IntPtr instance, IntPtr parameter);
    [DllImport("user32.dll")] private static extern bool DestroyWindow(IntPtr handle);
    [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr handle);
    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr handle, IntPtr processId);
    [DllImport("user32.dll")] private static extern bool AttachThreadInput(uint first, uint second, bool attach);
    [DllImport("user32.dll")] private static extern IntPtr SetFocus(IntPtr handle);
    [DllImport("user32.dll")] private static extern IntPtr GetFocus();
    [DllImport("user32.dll")] private static extern uint GetClipboardSequenceNumber();
    [DllImport("user32.dll")] private static extern bool OpenClipboard(IntPtr handle);
    [DllImport("user32.dll")] private static extern bool CloseClipboard();
    [DllImport("user32.dll")] private static extern IntPtr GetClipboardData(uint format);
    [DllImport("kernel32.dll")] private static extern IntPtr GlobalLock(IntPtr handle);
    [DllImport("kernel32.dll")] private static extern bool GlobalUnlock(IntPtr handle);
    [DllImport("user32.dll", SetLastError = true)] private static extern bool RegisterHotKey(IntPtr handle, int id, uint modifiers, uint key);
    [DllImport("user32.dll")] private static extern bool UnregisterHotKey(IntPtr handle, int id);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetMessage(out Message message, IntPtr handle, uint min, uint max);
    [DllImport("user32.dll")] private static extern bool TranslateMessage(ref Message message);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr DispatchMessage(ref Message message);
    [DllImport("user32.dll")] private static extern bool PostThreadMessage(uint id, uint message, UIntPtr wparam, IntPtr lparam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr SendMessage(IntPtr handle, uint message, IntPtr wparam, IntPtr lparam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr handle, StringBuilder text, int count);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool SetWindowText(IntPtr handle, string text);
    [DllImport("user32.dll")] private static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);

    public static void Start() {
        thread = new Thread(() => {
            try {
                threadId = GetCurrentThreadId();
                var instance = GetModuleHandle(null);
                window = CreateWindowEx(0, "STATIC", "Sahh external runtime test", 0x10CF0000, 30, 30, 600, 160, IntPtr.Zero, IntPtr.Zero, instance, IntPtr.Zero);
                edit = CreateWindowEx(0, "EDIT", "hgsghl ugd;l", 0x50810004, 10, 10, 550, 80, window, IntPtr.Zero, instance, IntPtr.Zero);
                if (window == IntPtr.Zero || edit == IntPtr.Zero) throw new Exception("Cannot create runtime target");
                uint foregroundThread = GetWindowThreadProcessId(GetForegroundWindow(), IntPtr.Zero);
                bool attached = foregroundThread != 0 && foregroundThread != threadId && AttachThreadInput(threadId, foregroundThread, true);
                try { SetForegroundWindow(window); SetFocus(edit); }
                finally { if (attached) AttachThreadInput(threadId, foregroundThread, false); }
                SetFocus(edit);
                if (GetFocus() != edit) throw new Exception("Runtime EDIT control did not receive keyboard focus");
                SendMessage(edit, 0x00B1, IntPtr.Zero, new IntPtr(-1));
                ready.Set();
                Message message;
                while (GetMessage(out message, IntPtr.Zero, 0, 0) > 0) {
                    TranslateMessage(ref message);
                    DispatchMessage(ref message);
                }
            } catch (Exception error) {
                failure = error;
                ready.Set();
            } finally {
                if (window != IntPtr.Zero) DestroyWindow(window);
            }
        });
        thread.IsBackground = true;
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        if (!ready.Wait(TimeSpan.FromSeconds(10))) throw new Exception("Runtime target did not start");
        if (failure != null) throw failure;
        if (GetForegroundWindow() != window) throw new Exception("Runtime target did not receive foreground focus");
    }

    public static string Text() {
        var text = new StringBuilder(4096);
        GetWindowText(edit, text, text.Capacity);
        return text.ToString();
    }

    public static void SelectAll() { SendMessage(edit, 0x00B1, IntPtr.Zero, new IntPtr(-1)); }
    public static void ClearSelection() { SendMessage(edit, 0x00B1, new IntPtr(-1), new IntPtr(-1)); }
    public static string ClipboardText() {
        if (!OpenClipboard(IntPtr.Zero)) return "<clipboard busy>";
        try {
            IntPtr memory = GetClipboardData(13);
            if (memory == IntPtr.Zero) return "<no Unicode text>";
            IntPtr data = GlobalLock(memory);
            if (data == IntPtr.Zero) return "<cannot lock text>";
            try { return Marshal.PtrToStringUni(data); }
            finally { GlobalUnlock(memory); }
        } finally { CloseClipboard(); }
    }
    public static string PrepareAndDiagnose() {
        SetWindowText(edit, "Sahh test sentinel");
        SelectAll();
        SendMessage(edit, 0x0301, IntPtr.Zero, IntPtr.Zero);
        string clipboard = ClipboardText();
        SetWindowText(edit, "hgsghl ugd;l");
        SelectAll();
        bool registered = RegisterHotKey(IntPtr.Zero, 0x6011, 3, 0x20);
        int error = Marshal.GetLastWin32Error();
        if (registered) UnregisterHotKey(IntPtr.Zero, 0x6011);
        return "copyProbe=" + clipboard + "; chordWasAvailable=" + registered + "; probeError=" + error + "; foreground=" + (GetForegroundWindow() == window) + "; selection=" + SendMessage(edit, 0x00B0, IntPtr.Zero, IntPtr.Zero);
    }
    public static string Diagnose() {
        return "foreground=" + (GetForegroundWindow() == window) + "; clipboardSequence=" + GetClipboardSequenceNumber() + "; clipboard=" + ClipboardText() + "; selection=" + SendMessage(edit, 0x00B0, IntPtr.Zero, IntPtr.Zero);
    }
    public static void Correct() {
        keybd_event(0x11, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x20, 0, 0, UIntPtr.Zero);
        Thread.Sleep(150);
        keybd_event(0x20, 0, 2, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        keybd_event(0x11, 0, 2, UIntPtr.Zero);
    }
    public static void Stop() {
        if (thread != null && thread.IsAlive) {
            PostThreadMessage(threadId, 0x0012, UIntPtr.Zero, IntPtr.Zero);
            if (!thread.Join(5000)) throw new Exception("Runtime target did not stop");
        }
    }
}
