# Screen reading + mouse helpers. Reads pixels only; never touches Roblox's or Discord's memory, and never changes their files.
Add-Type -AssemblyName System.Drawing, System.Windows.Forms, System.Runtime.WindowsRuntime
if (-not ('TR.Win' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Runtime.InteropServices;
namespace TR {
 // Name comparing. Done here because the same thing in PowerShell froze the bot for many seconds once there were lots of names.
 public static class Names {
  static System.Collections.Generic.Dictionary<string,string> seen = new System.Collections.Generic.Dictionary<string,string>();
  public static string Key(string s) {
   if (string.IsNullOrEmpty(s)) return ""; string k; if (seen.TryGetValue(s, out k)) return k;
   System.Text.StringBuilder b = new System.Text.StringBuilder(s.Length);
   foreach (char c0 in s.ToLower()) { char c = c0; if (c == '1' || c == 'l' || c == '|' || c == '!') c = 'i'; else if (c == '0') c = 'o';
    if ((c >= 'a' && c <= 'z') || (c >= '2' && c <= '9')) b.Append(c); }
   if (seen.Count > 20000) seen.Clear(); k = b.ToString(); seen[s] = k; return k; }
  static int Dist(string a, string b) { int[] p = new int[b.Length + 1]; for (int j = 0; j <= b.Length; j++) p[j] = j;
   for (int i = 1; i <= a.Length; i++) { int[] c = new int[b.Length + 1]; c[0] = i;
    for (int j = 1; j <= b.Length; j++) c[j] = Math.Min(Math.Min(c[j-1] + 1, p[j] + 1), p[j-1] + (a[i-1] == b[j-1] ? 0 : 1)); p = c; }
   return p[b.Length]; }
  static string Digits(string a) { System.Text.StringBuilder b = new System.Text.StringBuilder(); foreach (char c in a) if (c <= '9') b.Append(c); return b.ToString(); }
  static bool SameKey(string a, string b) { if (a.Length == 0 || b.Length == 0) return false; if (a == b) return true;
   int max = Math.Min(a.Length, b.Length) / 8; if (Math.Abs(a.Length - b.Length) > max || max == 0) return false;
   return Digits(a) == Digits(b) && Dist(a, b) <= max; }
  public static bool Same(string a, string b) { return SameKey(Key(a), Key(b)); }
  public static bool Cut(string s, string full) { string a = Key(s), b = Key(full); return a.Length >= 10 && b.Length > a.Length && b.StartsWith(a, StringComparison.Ordinal); }
  static string Bare(string k) { return k.StartsWith("trader", StringComparison.Ordinal) || k.StartsWith("tradea", StringComparison.Ordinal) ? k.Substring(6) : k; }
  public static bool Near(string x, string y) { if (Same(x, y)) return true; string a = Bare(Key(x)), b = Bare(Key(y)); int max = Math.Max(a.Length, b.Length) * 3 / 10;
   if (Math.Min(a.Length, b.Length) < 6 || Math.Abs(a.Length - b.Length) > max) return false; return Dist(a, b) <= max; }
  // First name in the list that matches, or null
  public static string Find(System.Collections.IEnumerable list, string n) { if (list == null) return null; string k = Key(n); foreach (object o in list) { if (o == null) continue; string t = o.ToString(); if (SameKey(Key(t), k)) return t; } return null; }
  public static string[] FindNear(System.Collections.IEnumerable list, string n) { System.Collections.Generic.List<string> r = new System.Collections.Generic.List<string>(); foreach (object o in list) if (Near(o.ToString(), n)) r.Add(o.ToString()); return r.ToArray(); }
  public static string[] FindCut(System.Collections.IEnumerable list, string n) { System.Collections.Generic.List<string> r = new System.Collections.Generic.List<string>(); foreach (object o in list) { string t = o.ToString(); if (Cut(t, n) || Cut(n, t)) r.Add(t); } return r.ToArray(); }
  public static double Different(string a, string b) { int m = Math.Max(a.Length, b.Length); return m == 0 ? 0 : (double)Dist(a, b) / m; }
 }
 public static class Win {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L,T,R,B; }
  [StructLayout(LayoutKind.Sequential)] public struct PT { public int X,Y; }
  [StructLayout(LayoutKind.Sequential)] struct LII { public uint cb; public uint t; }
  [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
  [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h, ref PT p);
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(PT p);
  [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint f);
  [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint f);
  // Which program's window a click at this spot would really land on
  public static IntPtr TopAt(int x, int y) { PT p; p.X = x; p.Y = y; return GetAncestor(WindowFromPoint(p), 2); }
  // Lifts a window above the others without leaving it stuck on top
  public static void Raise(IntPtr h) { SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x13); SetWindowPos(h, new IntPtr(-2), 0, 0, 0, 0, 0x13); }
  // Restarts Windows' "nobody's here" timers for the PC and screen. Changes no setting; stops mattering when the bot stops.
  public static void StayAwake() { SetThreadExecutionState(3); }
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out PT p);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, int x, int y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int k);
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LII l);
  [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  public static void TapAlt() { keybd_event(0x12,0,0,UIntPtr.Zero); keybd_event(0x12,0,2,UIntPtr.Zero); }
  static void Key(byte k, byte s) { keybd_event(k,s,0,UIntPtr.Zero); System.Threading.Thread.Sleep(25); keybd_event(k,s,2,UIntPtr.Zero); System.Threading.Thread.Sleep(25); }
  // Arrow and Delete only count as themselves with the "extended" flag
  static void KeyX(byte k, byte s) { keybd_event(k,s,1,UIntPtr.Zero); System.Threading.Thread.Sleep(25); keybd_event(k,s,3,UIntPtr.Zero); System.Threading.Thread.Sleep(25); }
  static void Tap(byte k, byte s, uint ext) { keybd_event(k,s,ext,UIntPtr.Zero); System.Threading.Thread.Sleep(10); keybd_event(k,s,ext|2,UIntPtr.Zero); System.Threading.Thread.Sleep(10); }
  // Quick version for bets: no Enter, and only clears the box when asked
  public static void TypeFast(int n, bool clear) {
   if (clear) { for (int i = 0; i < 6; i++) Tap(0x2E, 0x53, 1); for (int i = 0; i < 6; i++) Tap(0x08, 0x0E, 0); }
   foreach (char c in n.ToString()) Tap((byte)c, (byte)(c == '0' ? 0x0B : c - '0' + 1), 0); }
  public static void TypeNumber(int n) { TypeDigits(n); Key(0x0D, 0x1C); }
  // First try for a drop: the box only holds a digit or two, so clear less. A wrong number shows in the confirm box and is typed again the slow way.
  public static void TypeQuick(int n) {
   for (int r = 0; r < 2; r++) { for (int i = 0; i < 3; i++) Tap(0x08, 0x0E, 0); Tap(0x2E, 0x53, 1); Tap(0x2E, 0x53, 1); System.Threading.Thread.Sleep(30); }
   foreach (char c in n.ToString()) Tap((byte)c, (byte)(c == '0' ? 0x0B : c - '0' + 1), 0); Key(0x0D, 0x1C); }
  public static void TypeDigits(int n) { // clear the box, type digits (TypeNumber also presses Enter)
   // Twice, because the game can miss the first few keys while the box is still waking up (that turned 2 into 21)
   for (int r = 0; r < 2; r++) { for (int i = 0; i < 5; i++) Tap(0x08, 0x0E, 0); for (int i = 0; i < 5; i++) Tap(0x2E, 0x53, 1); System.Threading.Thread.Sleep(60); }
   foreach (char c in n.ToString()) Key((byte)c, (byte)(c == '0' ? 0x0B : c - '0' + 1)); }
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  // Finds a visible window of these processes whose title contains both texts, whatever else the app has open.
  public static IntPtr FindTitled(int[] pids, string a, string b) {
   IntPtr hit = IntPtr.Zero;
   EnumWindows(delegate(IntPtr h, IntPtr l) { uint p; GetWindowThreadProcessId(h, out p);
    if (Array.IndexOf(pids, (int)p) < 0 || !IsWindowVisible(h)) return true;
    System.Text.StringBuilder s = new System.Text.StringBuilder(400); GetWindowText(h, s, 400); string t = s.ToString();
    if (t.IndexOf(a, StringComparison.OrdinalIgnoreCase) < 0 || t.IndexOf(b, StringComparison.OrdinalIgnoreCase) < 0) return true;
    hit = h; return false; }, IntPtr.Zero);
   return hit;
  }
  [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint f);
  public static Rectangle Bounds(IntPtr h) { RECT r; GetWindowRect(h, out r); return Rectangle.FromLTRB(r.L, r.T, r.R, r.B); }
  public static void Space() { keybd_event(0x20,0x39,0,UIntPtr.Zero); System.Threading.Thread.Sleep(120); keybd_event(0x20,0x39,2,UIntPtr.Zero); }
  public static void mouse_nudge() { mouse_event(1, 1, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(30); mouse_event(1, -1, 0, 0, UIntPtr.Zero); }
  // Slides onto the spot in small real moves, so the game notices the mouse has moved there.
  public static void SlideTo(int x, int y) { for (int i = 3; i >= 0; i--) { SetCursorPos(x - i * 4, y - i * 2); mouse_event(1, i % 2 == 0 ? 1 : -1, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(12); } SetCursorPos(x, y); }
  public static void Wheel(int d) { mouse_event(0x800,0,0,unchecked((uint)d),UIntPtr.Zero); }
  public static uint LastInput() { LII l = new LII(); l.cb = 8; GetLastInputInfo(ref l); return l.t; }
  public static double IdleSeconds() { return unchecked((uint)Environment.TickCount - LastInput()) / 1000.0; }
  public static PT Origin(IntPtr h) { PT p = new PT(); ClientToScreen(h, ref p); return p; }
  public static Bitmap Capture(IntPtr h) {
   RECT w, c; GetWindowRect(h, out w); GetClientRect(h, out c); PT o = Origin(h);
   int W = w.R-w.L, H = w.B-w.T; if (W < 50 || H < 50 || c.R < 50 || c.B < 50) return null;
   using (Bitmap b = new Bitmap(W, H)) {
    using (Graphics g = Graphics.FromImage(b)) { IntPtr dc = g.GetHdc(); PrintWindow(h, dc, 2); g.ReleaseHdc(dc); }
    Rectangle r = Rectangle.Intersect(new Rectangle(o.X-w.L, o.Y-w.T, c.R, c.B), new Rectangle(0,0,W,H));
    return b.Clone(r, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
   }
  }
  public static void Click() { mouse_event(1, 1, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(60);
   mouse_event(2,0,0,0,UIntPtr.Zero); System.Threading.Thread.Sleep(50); mouse_event(4,0,0,0,UIntPtr.Zero); }
 }
}
'@ }
[void][TR.Win]::SetThreadDpiAwarenessContext([IntPtr](-4))
[void][Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType=WindowsRuntime]
[void][Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType=WindowsRuntime]
[void][Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics, ContentType=WindowsRuntime]
[void][Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType=WindowsRuntime]
$script:Ocr = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
$script:AsTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
  $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and
  $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1

# Remembers which step ran longest since the last look, so a freeze message can name it.
$script:stepName = ''; $script:stepAt = [Diagnostics.Stopwatch]::StartNew(); $script:slowName = ''; $script:slowMs = 0
function Step([string]$name) { $ms = $script:stepAt.ElapsedMilliseconds; if ($ms -gt $script:slowMs) { $script:slowMs = $ms; $script:slowName = $script:stepName }; $script:stepName = $name; $script:stepAt.Restart() }
function Wait-Op($op, [type]$type) {
  $t = $script:AsTask.MakeGenericMethod($type).Invoke($null, @($op)); $e = [Environment]::TickCount + 10000
  # Reading takes a moment, so keep listening for your bet keys meanwhile.
  while (!$t.Wait(30) -and [Environment]::TickCount -lt $e) { if ($script:whileReading) { [void](& $script:whileReading) } }
  $t.Result
}
# Returns words with x,y,w,h in the coordinates of the original bitmap.
function Read-Words([System.Drawing.Bitmap]$bmp, [System.Drawing.Rectangle]$area, [double]$zoom = 1) {
  Step 'preparing the picture'; $z = New-Object System.Drawing.Bitmap ([int]($area.Width * $zoom)), ([int]($area.Height * $zoom))
  $g = [System.Drawing.Graphics]::FromImage($z); $g.InterpolationMode = 'HighQualityBicubic'
  $g.DrawImage($bmp, (New-Object System.Drawing.Rectangle 0,0,$z.Width,$z.Height), $area, 'Pixel'); $g.Dispose()
  $s = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
  # One reader can only do one read at a time, so a bet placed in the middle of a read uses a second one.
  $eng = if ($script:reading) { if (!$script:Ocr2) { $script:Ocr2 = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages() }; $script:Ocr2 } else { $script:Ocr }
  $outer = $script:reading; $script:reading = $true
  try {
    $net = [System.IO.WindowsRuntimeStreamExtensions]::AsStream($s)
    $z.Save($net, [System.Drawing.Imaging.ImageFormat]::Bmp); $net.Flush(); $s.Seek(0)
    $dec = Wait-Op ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($s)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $sb = Wait-Op ($dec.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
    Step 'reading text'; $res = Wait-Op ($eng.RecognizeAsync($sb)) ([Windows.Media.Ocr.OcrResult])
    # Slanted scenery can make Windows rotate the whole picture before reading, so turn the positions back.
    $deg = if ($null -ne $res.TextAngle) { [double]$res.TextAngle } else { 0 }
    $sin = [Math]::Sin($deg * [Math]::PI / 180); $cos = [Math]::Cos($deg * [Math]::PI / 180); $mx = $z.Width / 2; $my = $z.Height / 2
    Step 'sorting words'; $n = 0
    foreach ($line in $res.Lines) { $n++; foreach ($w in $line.Words) { $r = $w.BoundingRect
      $rw = $r.Width; $rh = $r.Height; $rx = $r.X; $ry = $r.Y
      if ([Math]::Abs($deg) -gt .05) { $dx = $rx + $rw / 2 - $mx; $dy = $ry + $rh / 2 - $my
        $rh = [Math]::Max($rh - $rw * [Math]::Abs($sin), $rh * .5)
        $rx = $mx + $dx * $cos - $dy * $sin - $rw / 2; $ry = $my + $dx * $sin + $dy * $cos - $rh / 2 }
      [pscustomobject]@{ t=$w.Text; x=$area.X+$rx/$zoom; y=$area.Y+$ry/$zoom; w=$rw/$zoom; h=$rh/$zoom; line=$n; angle=$deg } } }
  } finally { $script:reading = $outer; $s.Dispose(); $z.Dispose() }
}
# Problem pictures are saved small (about 0.2 MB instead of 5).
function Save-Small([System.Drawing.Bitmap]$b, [string]$path) {
  $k = [Math]::Min(1.0, 1600 / $b.Width); $z = New-Object System.Drawing.Bitmap $b, ([int]($b.Width * $k)), ([int]($b.Height * $k)); try { $z.Save($path, [System.Drawing.Imaging.ImageFormat]::Jpeg) } finally { $z.Dispose() }
}
function Get-GameWindow { (Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1).MainWindowHandle }
# By title, because Discord's hidden "Discord Overlay" window takes over as its main window while you're in a game.
function Get-DiscordWindow {
  $ids = [int[]]@((Get-Process Discord -ErrorAction SilentlyContinue).Id); if (!$ids) { return $null }
  $h = [TR.Win]::FindTitled($ids, 'item-drops', 'Trade Revival'); if ($h -ne [IntPtr]::Zero) { $h }
}

# Puts this program's window on the second monitor, in the spot that covers Discord the least.
function Move-ToSecondMonitor([IntPtr]$me = [TR.Win]::GetConsoleWindow()) {
  if ($me -eq [IntPtr]::Zero) { return }
  $all = [System.Windows.Forms.Screen]::AllScreens
  $scr = $all | Where-Object { !$_.Primary } | Select-Object -First 1; if (!$scr) { $scr = $all[0] }
  $a = $scr.WorkingArea; $w = [Math]::Min(1000, $a.Width - 20); $h = 420; $x = $a.Right - $w - 10
  $d = Get-DiscordWindow; $dr = if ($d) { [TR.Win]::Bounds($d) } else { [System.Drawing.Rectangle]::Empty }
  $y = @(($a.Bottom - $h - 10), ($a.Top + 10)) | Sort-Object { $o = [System.Drawing.Rectangle]::Intersect($dr, (New-Object System.Drawing.Rectangle $x, $_, $w, $h)); $o.Width * $o.Height } | Select-Object -First 1
  [void][TR.Win]::SetWindowPos($me, [IntPtr]::Zero, $x, $y, $w, $h, 0x50)
}
