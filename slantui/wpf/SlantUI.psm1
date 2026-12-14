<#
  SlantUI for WPF.

  A PowerShell window written with WPF can wear this design without copying a
  hex value out of anything. The colours, the lengths and the band's four
  numbers come out of SlantUI.Tokens.psd1, which the Python writes, and the
  band's profile is built here by the same maths slantui/geometry.py uses.
  A test runs both and compares them, so the two cannot drift.

  Nothing here needs Python at run time. Copy this file and the .psd1 next to
  an application and it works on a machine that has never heard of the
  library.

      Import-Module .\SlantUI.psm1

      $b = Get-SlantBrushes                      # the default palette
      $window.Background = $b['surface-0']
      $header.Background = $b['surface-1']
      $label.Foreground  = $b['text-2']

      # the oblique band, across a title bar 1040 wide whose name ends at 210
      $path.Data = Get-SlantBandGeometry -Width 1040 -BrandWidth 210

  A window can wear the whole thing instead of borrowing its colours. One
  call takes a window an application has already built, takes its Windows
  frame off, and puts the band above what was inside it:

      $chrome = Install-SlantWindow -Window $window -Bold 'My' -Name ' App'

  The window is then frameless, it drags by its band, it resizes from its
  eight edges, and it maximises onto the work area without ever being zoomed
  by Windows. The credit line the licence asks for is written by this module
  and not by the application. Read the notes above Install-SlantWindow before
  changing any of it.

  WPF is loaded only by the calls that draw. Get-SlantPalette and
  Get-SlantMetric work in any PowerShell, including one with no display.
#>

Set-StrictMode -Version 2.0

$script:SlantData = $null
$script:SlantBrushCache = @{}

function Get-SlantDataPath {
    <#  .SYNOPSIS  The data file this module reads.  #>
    Join-Path $PSScriptRoot 'SlantUI.Tokens.psd1'
}

function Get-SlantTokens {
    <#  .SYNOPSIS  The whole data file: roles, metrics, band, palettes.
        Read once and kept, because a window asks for a colour hundreds of
        times while it is being built.  #>
    if ($null -eq $script:SlantData) {
        $script:SlantData = Import-PowerShellDataFile -Path (Get-SlantDataPath)
    }
    return $script:SlantData
}

function Get-SlantPaletteNames {
    <#  .SYNOPSIS  Every palette this library ships, by slug.  #>
    @((Get-SlantTokens).Palettes.Keys | Sort-Object)
}

function Resolve-SlantSlug([string]$Slug) {
    $t = Get-SlantTokens
    if ([string]::IsNullOrWhiteSpace($Slug)) { return $t.Default }
    if (-not $t.Palettes.ContainsKey($Slug)) {
        throw "No palette called '$Slug'. Known: $((Get-SlantPaletteNames) -join ', ')"
    }
    return $Slug
}

function Get-SlantPalette {
    <#  .SYNOPSIS  One palette: a role to CSS hex map, with the WPF form beside it.
        .EXAMPLE   (Get-SlantPalette).Values['accent']        #>
    param([string]$Slug)
    (Get-SlantTokens).Palettes[(Resolve-SlantSlug $Slug)]
}

function Get-SlantColor {
    <#  .SYNOPSIS  One role as a hex string WPF parses, alpha first.  #>
    param([Parameter(Mandatory = $true)][string]$Role, [string]$Slug)
    $p = Get-SlantPalette $Slug
    if (-not $p.Wpf.ContainsKey($Role)) {
        throw "No role called '$Role'. The vocabulary is in Get-SlantTokens().Roles"
    }
    $p.Wpf[$Role]
}

function Get-SlantMetric {
    <#  .SYNOPSIS  One length, as a number with no unit on it, or a plain
                   number: a weight, a line height, a stroke.
        .EXAMPLE   Get-SlantMetric 'tbar-h'      44  #>
    param([Parameter(Mandatory = $true)][string]$Name)
    $t = Get-SlantTokens
    if (-not $t.MetricNumbers.ContainsKey($Name)) {
        if ($t.Numbers.ContainsKey($Name)) { return $t.Numbers[$Name] }
        if ($t.Fonts.ContainsKey($Name)) { return $t.Fonts[$Name] }
        throw "No metric called '$Name'. Known: $(($t.MetricNumbers.Keys | Sort-Object) -join ', ')"
    }
    $t.MetricNumbers[$Name]
}

function Get-SlantBandRole {
    <#  .SYNOPSIS  The role a part of the title band is in, as the page's own
                   rule says: band, name, strong, credit, disc, disc-hover,
                   disc-down, lift, glyph, hover, hover-glyph, close,
                   close-glyph, strip.
        .EXAMPLE   Get-SlantBandRole 'name'      text-2  #>
    param([Parameter(Mandatory = $true)][string]$Part)
    $roles = (Get-SlantTokens).BandRoles
    if (-not $roles.ContainsKey($Part)) {
        throw "No part of the band called '$Part'. Known: $(($roles.Keys | Sort-Object) -join ', ')"
    }
    $roles[$Part]
}

# ── the drawing half. WPF is loaded here and nowhere above. ─────────────────
function Initialize-SlantWpf {
    if (-not ('System.Windows.Media.Brush' -as [type])) {
        Add-Type -AssemblyName PresentationCore
        Add-Type -AssemblyName PresentationFramework
        Add-Type -AssemblyName WindowsBase
    }
}

function New-SlantBrush {
    <#  .SYNOPSIS  A frozen SolidColorBrush from a hex string.
        Takes either form: #AARRGGBB as this module's data carries it, or the
        #RRGGBBAA a stylesheet would, with the alpha moved for you.  #>
    param([Parameter(Mandatory = $true)][string]$Hex)
    Initialize-SlantWpf
    $h = $Hex.TrimStart('#')
    if ($h.Length -eq 3) { $h = ($h.ToCharArray() | ForEach-Object { "$_$_" }) -join '' }
    $c = [System.Windows.Media.ColorConverter]::ConvertFromString('#' + $h)
    $brush = New-Object System.Windows.Media.SolidColorBrush $c
    $brush.Freeze()
    return $brush
}

function ConvertTo-SlantColorRef {
    <#  .SYNOPSIS  A role as the integer Windows wants, 0x00BBGGRR.

        The DWM takes its colours as a COLORREF and not as a string, and it
        puts the channels in the other order: DwmSetWindowAttribute with
        CAPTION_COLOR, TEXT_COLOR or BORDER_COLOR is the one place an
        application hands Windows a colour by number. Getting the order
        wrong paints the caption in the complement of what was meant, which
        reads as a broken window and not as a typo.

        .EXAMPLE
            $ref = ConvertTo-SlantColorRef (Get-SlantColor 'surface-0')
            [void][Desk.Shell]::DwmSetWindowAttribute($h, 35, [ref]$ref, 4)  #>
    param([Parameter(Mandatory = $true)][string]$Hex)
    $h = $Hex.TrimStart('#')
    if ($h.Length -eq 3) { $h = ($h.ToCharArray() | ForEach-Object { "$_$_" }) -join '' }
    if ($h.Length -eq 8) { $h = $h.Substring(2) }      # #AARRGGBB: the alpha goes
    if ($h.Length -ne 6) { throw "not a colour: '$Hex'" }
    $r = [Convert]::ToInt32($h.Substring(0, 2), 16)
    $g = [Convert]::ToInt32($h.Substring(2, 2), 16)
    $b = [Convert]::ToInt32($h.Substring(4, 2), 16)
    return ($b -shl 16) -bor ($g -shl 8) -bor $r
}

function Get-SlantBrushes {
    <#  .SYNOPSIS  Every role of a palette as a frozen brush, by role name.
        .EXAMPLE   $b = Get-SlantBrushes; $win.Background = $b['surface-0']  #>
    param([string]$Slug)
    $slug = Resolve-SlantSlug $Slug
    if ($script:SlantBrushCache.ContainsKey($slug)) { return $script:SlantBrushCache[$slug] }
    $p = Get-SlantPalette $slug
    $out = @{}
    foreach ($role in $p.Wpf.Keys) { $out[$role] = New-SlantBrush $p.Wpf[$role] }
    $script:SlantBrushCache[$slug] = $out
    return $out
}

# ── the band ────────────────────────────────────────────────────────────────
# The profile and the rounding are slantui/geometry.py, line for line. Keep
# them that way: tests/test_wpf.py runs this module and that module on the
# same widths and compares the paths.

function Format-SlantCoord([double]$v) {
    <#  A coordinate to two places, the way a browser's toFixed writes it:
        the closest two place number to the value the double actually holds,
        and the larger one on a tie.

        Two shortcuts look like that and are not. Multiplying by a hundred
        first turns 2.67499999999999982 into exactly 267.5 on the way, and
        answers 2.68 where a browser says 2.67. Math.Round on the double has
        its own version of the same trouble. So the double is written out at
        full precision, where G17 tells one double from the next, and the
        rounding happens in decimal, which is exact.  #>
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $d = [decimal]::Parse($v.ToString('G17', $inv), [Globalization.NumberStyles]::Float, $inv)
    $r = [Math]::Round($d, 2, [MidpointRounding]::AwayFromZero)
    if ($r -eq 0) { $r = [Math]::Abs($r) }
    return $r.ToString('0.00', $inv)
}

function Get-SlantBandPoints {
    <#  .SYNOPSIS  The six vertices of the band, clockwise from the top left.
        Width is the window's, BrandWidth is where the application's name
        ends: the oblique starts there, so the band is cut to the real
        layout and never to a guess.  #>
    param(
        [Parameter(Mandatory = $true)][double]$Width,
        [Parameter(Mandatory = $true)][double]$BrandWidth,
        [double]$Height = 0, [double]$Thin = 0, [double]$Slant = 0, [double]$Join = -1
    )
    if ($Height -le 0) { $Height = [double](Get-SlantMetric 'tbar-h') }
    if ($Thin -le 0) { $Thin = [double](Get-SlantMetric 'tbar-thin') }
    if ($Slant -le 0) { $Slant = [double](Get-SlantMetric 'tbar-slant') }
    if ($Join -lt 0) { $Join = [double](Get-SlantMetric 'tbar-join') }

    $x1 = $BrandWidth
    $x2 = [Math]::Min($Width, $x1 + $Slant)
    return @(
        @{ X = 0.0;    Y = 0.0;     R = 0.0 },
        @{ X = $Width; Y = 0.0;     R = 0.0 },
        @{ X = $Width; Y = $Thin;   R = 0.0 },
        @{ X = $x2;    Y = $Thin;   R = $Join },
        @{ X = $x1;    Y = $Height; R = $Join },
        @{ X = 0.0;    Y = $Height; R = 0.0 }
    )
}

function Get-SlantRoundedPolyPath {
    <#  .SYNOPSIS  A closed path through the points, each corner rounded by
        its own R. The corner is a quadratic whose control point is the
        vertex, trimmed to half the shorter of the two sides.  #>
    param([Parameter(Mandatory = $true)][array]$Points)
    $n = $Points.Count
    $sb = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $n; $i++) {
        $cur = $Points[$i]
        $prev = $Points[(($i - 1) + $n) % $n]
        $next = $Points[($i + 1) % $n]
        $head = 'L'
        if ($i -eq 0) { $head = 'M' }
        if ($cur.R -le 0) {
            [void]$sb.Append(('{0}{1},{2} ' -f $head, (Format-SlantCoord $cur.X), (Format-SlantCoord $cur.Y)))
            continue
        }
        $v1x = $prev.X - $cur.X; $v1y = $prev.Y - $cur.Y
        $v2x = $next.X - $cur.X; $v2y = $next.Y - $cur.Y
        $l1 = [Math]::Sqrt($v1x * $v1x + $v1y * $v1y); if ($l1 -eq 0) { $l1 = 1.0 }
        $l2 = [Math]::Sqrt($v2x * $v2x + $v2y * $v2y); if ($l2 -eq 0) { $l2 = 1.0 }
        $a = [Math]::Min($cur.R, $l1 / 2); $b = [Math]::Min($cur.R, $l2 / 2)
        $p1x = $cur.X + $v1x / $l1 * $a; $p1y = $cur.Y + $v1y / $l1 * $a
        $p2x = $cur.X + $v2x / $l2 * $b; $p2y = $cur.Y + $v2y / $l2 * $b
        [void]$sb.Append(('{0}{1},{2} ' -f $head, (Format-SlantCoord $p1x), (Format-SlantCoord $p1y)))
        [void]$sb.Append(('Q{0},{1} {2},{3} ' -f (Format-SlantCoord $cur.X), (Format-SlantCoord $cur.Y),
                                                 (Format-SlantCoord $p2x), (Format-SlantCoord $p2y)))
    }
    [void]$sb.Append('Z')
    return $sb.ToString()
}

function Get-SlantBandPath {
    <#  .SYNOPSIS  The band as one path string, in the SVG mini language.
        The same string the page puts in clip-path, which is the point: one
        set of numbers, two renderers.  #>
    param(
        [Parameter(Mandatory = $true)][double]$Width,
        [Parameter(Mandatory = $true)][double]$BrandWidth,
        [double]$Height = 0, [double]$Thin = 0, [double]$Slant = 0, [double]$Join = -1
    )
    Get-SlantRoundedPolyPath (Get-SlantBandPoints -Width $Width -BrandWidth $BrandWidth `
        -Height $Height -Thin $Thin -Slant $Slant -Join $Join)
}

function Get-SlantBandGeometry {
    <#  .SYNOPSIS  The same profile as a WPF Geometry, ready for a Path's Data
        or for a Border's Clip.  #>
    param(
        [Parameter(Mandatory = $true)][double]$Width,
        [Parameter(Mandatory = $true)][double]$BrandWidth,
        [double]$Height = 0, [double]$Thin = 0, [double]$Slant = 0, [double]$Join = -1
    )
    Initialize-SlantWpf
    $d = Get-SlantBandPath -Width $Width -BrandWidth $BrandWidth `
        -Height $Height -Thin $Thin -Slant $Slant -Join $Join
    $g = [System.Windows.Media.Geometry]::Parse($d)
    $g.Freeze()
    return $g
}


# ── the window ──────────────────────────────────────────────────────────────
# Everything above draws with the design. This draws the window itself: a
# frameless WPF window whose title bar is the oblique band, with the name on
# the left, the credit line the licence asks for in the middle, and the
# window buttons on the right.
#
#     $chrome = Install-SlantWindow -Window $w -Bold 'My' -Name ' App'
#
# takes a window an application has already built and puts the title bar
# above whatever was inside it, so the application's own layout is untouched
# and gains a row. What comes back carries the parts and the state changes.
#
# Four things in here are not obvious and each has a reason written above it:
# the real Win32 frame behind a frameless window, the hit test that gives the
# edges back, a maximise that is a real zoom with the work area as its client
# area, and the colour WPF clears the window to, made the page's.

$script:SlantChromeReady = $false
$script:SlantCreditText = 'Layout by Federico Salerno'

# The window procedure is C# and not PowerShell, and that is not a taste.
# A scriptblock converted to a delegate is handed a copy of a parameter
# passed by reference, so the `handled` flag an HwndSource hook sets never
# reaches the caller and WM_NCCALCSIZE goes on being answered by Windows.
# Measured on 2026-09-18: the flag reads back true inside the scriptblock
# and the frame is still there. A subclass whose procedure is compiled has
# no such gap, and it is the same technique the browsers use.
$script:SlantChromeSource = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace SlantUI
{
    // The Win32 side of a frameless window: the frame that is there so the
    // window still animates, the messages that hide it again, and the edges
    // given back by hand.
    public static class Chrome
    {
        public delegate IntPtr SubclassProc(IntPtr h, uint msg, IntPtr w, IntPtr l, IntPtr id, IntPtr data);

        [DllImport("comctl32.dll")]
        static extern bool SetWindowSubclass(IntPtr h, SubclassProc p, IntPtr id, IntPtr data);
        [DllImport("comctl32.dll")]
        static extern bool RemoveWindowSubclass(IntPtr h, SubclassProc p, IntPtr id);
        [DllImport("comctl32.dll")]
        static extern IntPtr DefSubclassProc(IntPtr h, uint msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
        static extern IntPtr GetWindowLongPtr(IntPtr h, int index);
        [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")]
        static extern IntPtr SetWindowLongPtr(IntPtr h, int index, IntPtr value);
        [DllImport("user32.dll")]
        static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
        [DllImport("user32.dll")]
        static extern bool GetWindowRect(IntPtr h, out RECT r);
        [DllImport("user32.dll")]
        static extern bool GetClientRect(IntPtr h, out RECT r);
        [DllImport("user32.dll")]
        static extern IntPtr MonitorFromWindow(IntPtr h, int flags);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern bool GetMonitorInfoW(IntPtr monitor, ref MONITORINFO mi);
        [DllImport("user32.dll")]
        public static extern bool IsZoomed(IntPtr h);
        [DllImport("dwmapi.dll")]
        static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int value, int size);
        [DllImport("dwmapi.dll")]
        static extern int DwmFlush();
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
        static extern int SetCurrentProcessExplicitAppUserModelID(string id);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern IntPtr LoadImage(IntPtr inst, string name, uint type, int cx, int cy, uint flags);
        [DllImport("user32.dll")]
        static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")]
        static extern int GetSystemMetrics(int index);
        [DllImport("user32.dll")]
        static extern IntPtr MonitorFromRect(ref RECT r, int flags);
        [DllImport("user32.dll")]
        static extern bool ReleaseCapture();
        [DllImport("user32.dll")]
        static extern bool ClientToScreen(IntPtr h, ref POINT p);

        [StructLayout(LayoutKind.Sequential)]
        public struct RECT { public int Left, Top, Right, Bottom; }
        [StructLayout(LayoutKind.Sequential)]
        public struct POINT { public int X, Y; }
        [StructLayout(LayoutKind.Sequential)]
        struct MONITORINFO { public int cbSize; public RECT rcMonitor; public RECT rcWork; public int dwFlags; }

        const int GWL_STYLE = -16;
        // caption, thickframe, minimize box, maximize box, system menu
        const long WS_FRAME = 0x00C00000L | 0x00040000L | 0x00020000L | 0x00010000L | 0x00080000L;
        const uint SWP_FRAMECHANGED = 0x0020 | 0x0002 | 0x0001 | 0x0004 | 0x0010;
        const uint WM_NCDESTROY = 0x0082;
        const uint WM_NCCALCSIZE = 0x0083;
        const uint WM_NCHITTEST = 0x0084;
        const uint WM_NCACTIVATE = 0x0086;
        const uint WM_SYSCOMMAND = 0x0112;
        // The modal loop Windows runs while a window is being dragged by an
        // edge or by its band. Everything between these two is one gesture.
        const uint WM_ENTERSIZEMOVE = 0x0231;
        const uint WM_EXITSIZEMOVE = 0x0232;
        const uint SWP_NOZORDER = 0x0004;
        const uint SWP_NOACTIVATE = 0x0010;
        const uint SWP_NOOWNERZORDER = 0x0200;

        class Win
        {
            public int Border;
            public int Corner;
            public bool Resize;
            public bool Max;
            public Func<IntPtr, int, bool> OnCommand;
            public Action<IntPtr, bool> OnSizing;
            public bool Sizing;
            public SubclassProc Proc;
        }

        static readonly Dictionary<IntPtr, Win> _windows = new Dictionary<IntPtr, Win>();
        // The delegate handed to SetWindowSubclass is called from native code
        // long after this method returns, so a reference has to outlive it.
        static readonly List<SubclassProc> _keep = new List<SubclassProc>();

        static Win Of(IntPtr h)
        {
            Win s;
            lock (_windows) { _windows.TryGetValue(h, out s); }
            return s;
        }

        // Give the window the frame styles it needs to be animated by Windows
        // when it minimises, restores and closes, subclass it so the caption
        // and the borders are never laid out, and ask the DWM for the rounded
        // corners a frameless window has to ask for and for no outline.
        public static void Dress(IntPtr h, int border, int corner, bool resize)
        {
            bool first;
            SubclassProc old = null;
            lock (_windows)
            {
                Win had;
                first = !_windows.TryGetValue(h, out had);
                if (had != null) { old = had.Proc; }
                _windows[h] = new Win { Border = border, Corner = corner, Resize = resize };
            }
            if (first)
            {
                SubclassProc p = Proc;
                lock (_keep) { _keep.Add(p); }
                lock (_windows) { _windows[h].Proc = p; }
                SetWindowSubclass(h, p, (IntPtr)1, IntPtr.Zero);
            }
            else
            {
                lock (_windows) { _windows[h].Proc = old; }
            }
            long style = GetWindowLongPtr(h, GWL_STYLE).ToInt64() | WS_FRAME;
            SetWindowLongPtr(h, GWL_STYLE, (IntPtr)style);
            SetWindowPos(h, IntPtr.Zero, 0, 0, 0, 0, SWP_FRAMECHANGED);
            int round = 2;
            DwmSetWindowAttribute(h, 33, ref round, 4);      // DWMWA_WINDOW_CORNER_PREFERENCE
            int none = -2;
            DwmSetWindowAttribute(h, 34, ref none, 4);       // DWMWA_BORDER_COLOR, none at all
        }

        // Take the subclass off and drop the callback. A window that is going
        // away must not be left with a procedure pointing at managed code:
        // the process can be told to stop the moment one arrives after that.
        public static void Forget(IntPtr h)
        {
            Win s;
            lock (_windows)
            {
                if (!_windows.TryGetValue(h, out s)) { return; }
                _windows.Remove(h);
            }
            s.OnCommand = null;
            s.OnSizing = null;
            if (s.Proc != null)
            {
                RemoveWindowSubclass(h, s.Proc, (IntPtr)1);
                lock (_keep) { _keep.Remove(s.Proc); }
            }
        }
        public static bool Knows(IntPtr h) { return Of(h) != null; }

        public static void OnSysCommand(IntPtr h, Func<IntPtr, int, bool> f)
        {
            Win s = Of(h); if (s != null) s.OnCommand = f;
        }
        // A window moved and resized in one call.
        //
        // Writing Left, Top, Width and Height on a WPF window is four calls
        // into Windows, and each one is a WM_WINDOWPOSCHANGED that makes the
        // whole tree measure and arrange again. On a window with a document
        // in it that is four layout passes a frame, and it is what a state
        // change looked like: a stutter, not a move. One SetWindowPos is one
        // layout pass, and WPF reads its own Left, Top, Width and Height back
        // out of the message, so nothing drifts.
        //
        // Sizes are in real pixels here, not in the units WPF lays out in:
        // the caller converts.
        public static void Place(IntPtr h, int x, int y, int cx, int cy)
        {
            SetWindowPos(h, IntPtr.Zero, x, y, cx, cy,
                SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOOWNERZORDER);
        }

        // Told when a drag of an edge, or of the band, starts and ends, so an
        // application can stop its text reflowing on every pixel and let it
        // settle once at the end. The window procedure calls this; the return
        // value is nothing, so unlike the WM_NCCALCSIZE case a delegate made
        // from a scriptblock is fine here.
        public static void OnSizing(IntPtr h, Action<IntPtr, bool> f)
        {
            Win s = Of(h); if (s != null) s.OnSizing = f;
        }
        public static bool IsSizing(IntPtr h) { Win s = Of(h); return s != null && s.Sizing; }
        // The same signal, raised by the library itself around a state change
        // it animates: to the application a maximise and a drag of an edge
        // are the same thing, a size that is about to keep changing.
        public static void RaiseSizing(IntPtr h, bool active)
        {
            Win s = Of(h); if (s == null) return;
            if (s.Sizing == active) return;
            s.Sizing = active;
            if (s.OnSizing != null) { try { s.OnSizing(h, active); } catch { } }
        }
        public static void SetMaximized(IntPtr h, bool on) { Win s = Of(h); if (s != null) s.Max = on; }
        public static void SetResizable(IntPtr h, bool on) { Win s = Of(h); if (s != null) s.Resize = on; }
        public static void SetDark(IntPtr h, bool dark)
        {
            int v = dark ? 1 : 0;
            DwmSetWindowAttribute(h, 20, ref v, 4);          // DWMWA_USE_IMMERSIVE_DARK_MODE
        }
        // Windows' own state transitions scale a snapshot of the last frame,
        // which for a window like this one reads as a jump. A window that
        // animates its own geometry switches them off around the change so
        // nothing plays twice.
        public static void SetTransitions(IntPtr h, bool on)
        {
            int v = on ? 0 : 1;
            DwmSetWindowAttribute(h, 3, ref v, 4);           // DWMWA_TRANSITIONS_FORCEDISABLED
        }

        // A window the compositor keeps but does not show. A window shown
        // cloaked is laid out, rendered and composed like any other, and
        // uncloaked it appears with its first frame already drawn: no black
        // or white surface for the frame or two before WPF has painted, which
        // is what a window shown the ordinary way flashes.
        public static void Cloak(IntPtr h, bool on)
        {
            int v = on ? 1 : 0;
            DwmSetWindowAttribute(h, 13, ref v, 4);          // DWMWA_CLOAK
        }
        // Wait for the compositor to put out the next frame.
        public static void Flush() { DwmFlush(); }
        // The process's own identity on the taskbar: its windows group under
        // it and take its icon, not the host's. It has to be said before the
        // first window is created.
        public static void SetAppId(string id) { SetCurrentProcessExplicitAppUserModelID(id); }
        // The system's own drag, as if the caption had been pressed: from a
        // maximised window it restores under the cursor, snaps to the edges,
        // and does all of it the way every other window does.
        public static void DragByCaption(IntPtr h)
        {
            ReleaseCapture();
            SendMessage(h, 0x00A1, (IntPtr)2, IntPtr.Zero);              // WM_NCLBUTTONDOWN, HTCAPTION
        }
        // The window's icons from an .ico, each at the size Windows asks for:
        // the small one for the band of the taskbar thumbnail and Alt+Tab's
        // list, the big one for the taskbar. Left to WPF, the window takes
        // the first entry of the file and the taskbar shrinks it itself.
        public static void SetIcon(IntPtr h, string ico)
        {
            int[] which = { 0, 1 };
            int[] size = { GetSystemMetrics(49), GetSystemMetrics(11) };   // SM_CXSMICON, SM_CXICON
            for (int i = 0; i < 2; i++)
            {
                if (size[i] <= 0) continue;
                IntPtr hi = LoadImage(IntPtr.Zero, ico, 1, size[i], size[i], 0x0010);   // IMAGE_ICON, LR_LOADFROMFILE
                if (hi != IntPtr.Zero) SendMessage(h, 0x0080, (IntPtr)which[i], hi);    // WM_SETICON
            }
        }

        public static long Style(IntPtr h)
        {
            return GetWindowLongPtr(h, GWL_STYLE).ToInt64() & 0xFFFFFFFFL;
        }
        public static string Describe(IntPtr h)
        {
            RECT w, c;
            GetWindowRect(h, out w); GetClientRect(h, out c);
            return string.Format("style=0x{0:X8} window={1}x{2} client={3}x{4} zoomed={5}",
                Style(h), w.Right - w.Left, w.Bottom - w.Top,
                c.Right - c.Left, c.Bottom - c.Top, IsZoomed(h));
        }
        public static RECT Window(IntPtr h) { RECT r; GetWindowRect(h, out r); return r; }
        public static RECT Client(IntPtr h) { RECT r; GetClientRect(h, out r); return r; }
        // The client area where it is on the screen. On a maximised window
        // that is the work area of its screen, to the pixel, and nothing else.
        public static RECT ClientOnScreen(IntPtr h)
        {
            RECT c; GetClientRect(h, out c);
            POINT a = new POINT();
            ClientToScreen(h, ref a);
            RECT r = new RECT();
            r.Left = a.X; r.Top = a.Y;
            r.Right = a.X + (c.Right - c.Left); r.Bottom = a.Y + (c.Bottom - c.Top);
            return r;
        }
        // A system command sent the way Windows sends one: Win+Up is a
        // maximise, Win+Down on a maximised window a restore, and the taskbar
        // menu either. It goes through the window procedure, the subclass and
        // the application's own answer included, so a test of it is a test of
        // what the keys do.
        public static void SysCommand(IntPtr h, int command)
        {
            SendMessage(h, (int)WM_SYSCOMMAND, (IntPtr)command, IntPtr.Zero);
        }
        public static RECT WorkArea(IntPtr h)
        {
            MONITORINFO mi = new MONITORINFO();
            mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
            RECT r = new RECT();
            IntPtr m = MonitorFromWindow(h, 2);              // MONITOR_DEFAULTTONEAREST
            if (m != IntPtr.Zero && GetMonitorInfoW(m, ref mi)) { r = mi.rcWork; }
            return r;
        }

        // What a hit at this screen point would be. Public so a test can ask
        // without a mouse: Hit(h, x, y).
        public static int Hit(IntPtr h, int x, int y)
        {
            return HitTest(h, (IntPtr)(((long)y << 16) | ((long)x & 0xFFFF)));
        }

        // The window says the client area is the whole window, so Windows no
        // longer finds a border to grab. The eight edges are handed back
        // here instead, by measuring against the window rectangle. A
        // maximised window has none, as a maximised window should.
        static int HitTest(IntPtr h, IntPtr l)
        {
            Win s = Of(h);
            if (s == null || !s.Resize || s.Max || IsZoomed(h)) return 1;   // HTCLIENT
            long p = l.ToInt64();
            int x = (int)(short)(p & 0xFFFF);
            int y = (int)(short)((p >> 16) & 0xFFFF);
            RECT r; GetWindowRect(h, out r);
            int b = s.Border, c = s.Corner;
            bool left = x < r.Left + b, right = x >= r.Right - b;
            bool top = y < r.Top + b, bottom = y >= r.Bottom - b;
            bool leftish = x < r.Left + c, rightish = x >= r.Right - c;
            bool topish = y < r.Top + c, bottomish = y >= r.Bottom - c;
            if ((top && leftish) || (left && topish)) return 13;     // HTTOPLEFT
            if ((top && rightish) || (right && topish)) return 14;   // HTTOPRIGHT
            if ((bottom && leftish) || (left && bottomish)) return 16;
            if ((bottom && rightish) || (right && bottomish)) return 17;
            if (left) return 10;
            if (right) return 11;
            if (top) return 12;
            if (bottom) return 15;
            return 1;
        }

        static IntPtr Proc(IntPtr h, uint msg, IntPtr w, IntPtr l, IntPtr id, IntPtr data)
        {
            // The window is going for good. Let it finish being destroyed and
            // then take this procedure off it, which is the one moment the
            // documentation names and the one a window closed by Windows and
            // not by the application would otherwise miss.
            if (msg == WM_NCDESTROY)
            {
                IntPtr answer = DefSubclassProc(h, msg, w, l);
                Forget(h);
                return answer;
            }
            // The client area is the whole window, which is what takes the
            // caption and the borders out of the layout while their styles,
            // and with them the animations and the shadow, stay on.
            //
            // A maximised window is the exception, and the reason the library
            // once kept maximised as a state of its own. Windows puts a zoomed
            // window with its frame past the edges of the screen, eleven
            // pixels a side at 150 per cent, and a client area as large as the
            // window then loses those pixels of page. So a zoomed window is
            // given the work area of its screen as its client area, which is
            // exactly what is in sight: nothing is cut, and the window is a
            // real maximised window, with the system's own animation in and
            // out of it. The hand-made animation it replaces moved the frame
            // a step a frame while the page stayed behind at the old size,
            // and what was uncovered was black or the desktop (measured on
            // 2026-11-05: up to 64 per cent of a frame, 10 frames in 12).
            if (msg == WM_NCCALCSIZE && w != IntPtr.Zero)
            {
                if (IsZoomed(h))
                {
                    RECT r = (RECT)Marshal.PtrToStructure(l, typeof(RECT));
                    MONITORINFO mi = new MONITORINFO();
                    mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
                    IntPtr m = MonitorFromRect(ref r, 2);              // MONITOR_DEFAULTTONEAREST
                    if (m != IntPtr.Zero && GetMonitorInfoW(m, ref mi))
                        Marshal.StructureToPtr(mi.rcWork, l, false);
                }
                return IntPtr.Zero;
            }
            // Say the caption is still active, so nothing repaints one.
            if (msg == WM_NCACTIVATE) return DefSubclassProc(h, msg, w, (IntPtr)(-1));
            if (msg == WM_NCHITTEST) return (IntPtr)HitTest(h, l);
            // A drag of an edge or of the band starts a modal loop, and every
            // pixel of it is a WM_SIZE. An application told where the loop
            // begins and ends can freeze what would otherwise rewrap under
            // the hand, and reflow once when the hand lets go.
            if (msg == WM_ENTERSIZEMOVE) { RaiseSizing(h, true); }
            if (msg == WM_EXITSIZEMOVE) { RaiseSizing(h, false); }
            if (msg == WM_SYSCOMMAND)
            {
                Win s = Of(h);
                if (s != null && s.OnCommand != null)
                {
                    int cmd = (int)(w.ToInt64() & 0xFFF0);
                    // The window maximises itself, so Win+Up, Win+Down and
                    // the taskbar menu are offered to it first. An exception
                    // in an application's handler must not take the window
                    // procedure with it.
                    try { if (s.OnCommand(h, cmd)) return IntPtr.Zero; } catch { }
                }
            }
            return DefSubclassProc(h, msg, w, l);
        }
    }
}
'@

function Initialize-SlantChrome {
    <#  .SYNOPSIS  Load the window procedure, compiled once per machine.

        Add-Type with the source in memory runs the C# compiler on every
        start of the process, and on a window that wants to be on screen the
        moment its icon is clicked that is most of a second before anything
        can be drawn (measured on 2026-11-05: 0,8-0,9 s of a six second
        start). The DLL is built once, in the user's local data and not next
        to the module, for the same reason as the splash's (a synced drive
        locks a loaded DLL), and its name carries a hash of the source: a
        changed source builds a new one on a path nobody has opened.  #>
    if ($script:SlantChromeReady) { return }
    Initialize-SlantWpf
    if (-not ('SlantUI.Chrome' -as [type])) {
        $loaded = $false
        try {
            $dir = Join-Path $env:LOCALAPPDATA 'SlantUI'
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $sha = [System.Security.Cryptography.SHA1]::Create()
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($script:SlantChromeSource)
            $hash = (($sha.ComputeHash($bytes) | Select-Object -First 6 | ForEach-Object { $_.ToString('x2') }) -join '')
            $dll = Join-Path $dir "SlantUI.Chrome.$hash.dll"
            if (-not (Test-Path -LiteralPath $dll)) {
                Add-Type -TypeDefinition $script:SlantChromeSource -OutputAssembly $dll -ErrorAction Stop
                foreach ($v in @(Get-ChildItem -LiteralPath $dir -Filter 'SlantUI.Chrome.*.dll' -ErrorAction SilentlyContinue |
                                 Where-Object { $_.FullName -ne $dll })) {
                    try { Remove-Item -LiteralPath $v.FullName -Force -ErrorAction Stop } catch { }
                }
            }
            [void][Reflection.Assembly]::LoadFrom($dll)
            $loaded = ('SlantUI.Chrome' -as [type]) -ne $null
        } catch { $loaded = $false }
        if (-not $loaded) { Add-Type -TypeDefinition $script:SlantChromeSource }
    }
    $script:SlantChromeReady = $true
}

function Get-SlantCreditText {
    <#  .SYNOPSIS  The line the licence puts in the title bar.
        It is written by the library and not by the application, which is
        the point of it. See LICENSE, condition 2.  #>
    $script:SlantCreditText
}

function Set-SlantWindowFrame {
    <#  .SYNOPSIS  Give a window handle the frame styles and the subclass.
        .PARAMETER Border  How far from an edge a drag resizes, in pixels.
        .PARAMETER Corner  How far from a corner a drag resizes both ways.  #>
    param(
        [Parameter(Mandatory = $true)][IntPtr]$Handle,
        [int]$Border = -1, [int]$Corner = -1, [bool]$Resizable = $true)
    Initialize-SlantChrome
    if ($Border -lt 0) { $Border = [int](Get-SlantMetric 'rz') }
    if ($Corner -lt 0) { $Corner = [int](Get-SlantMetric 'rz-corner') }
    [SlantUI.Chrome]::Dress($Handle, $Border, $Corner, $Resizable)
}

function Set-SlantWindowScheme {
    <#  .SYNOPSIS  Tell Windows whether this window is dark or light, so the
        shadow and anything the system still draws agree with the palette.  #>
    param([Parameter(Mandatory = $true)][IntPtr]$Handle, [string]$Palette)
    Initialize-SlantChrome
    [SlantUI.Chrome]::SetDark($Handle, ((Get-SlantPalette $Palette).Scheme -eq 'dark'))
}

function Set-SlantWindowTransitions {
    <#  .SYNOPSIS  Windows' own state animation, on or off.  #>
    param([Parameter(Mandatory = $true)][IntPtr]$Handle, [bool]$Enabled)
    Initialize-SlantChrome
    [SlantUI.Chrome]::SetTransitions($Handle, $Enabled)
}

function Set-SlantWindowClear {
    <#  .SYNOPSIS  The colour WPF puts where the page has not been drawn yet,
        made the colour of the page.

        WPF renders on a thread of its own, and every frame starts by clearing
        the window to one colour, HwndTarget.BackgroundColor, before the tree
        is drawn over it. When the window grows, the render thread is told the
        new size at once and goes on drawing the tree it has, which is still
        laid out at the old size; what that tree does not reach is the clear
        colour until the UI thread has laid the page out again. Out of the box
        the colour is black (HwndTarget starts it at 0, 0, 0), and that is the
        black a maximise showed for a few frames on a page that takes time to
        lay out (measured on the night of 2026-11-05: four frames, up to 8.5
        per cent of the window, 192 to 242 ms after the command).

        The colour is the window's own background when that is one flat,
        opaque colour, and the palette's stage when the window has none. A
        background the clear colour shows through (a translucent brush, a
        gradient, an image) is left alone, and so is a layered window: there
        the clear colour is part of what the window looks like at rest.

        The window class is not the place for it. WPF registers a class of its
        own for every window, with the stock null brush, and it answers
        WM_ERASEBKGND itself without painting anything, so a brush put on the
        class is never drawn. Painting WM_ERASEBKGND by hand instead lays GDI
        over what the render thread has already put in the window.

        SLANTUI_NO_CLEAR=1 in the environment leaves the colour as WPF has it,
        so a measurement can be taken both ways on the same machine.

        A window whose background stops being a flat colour gets back the
        colour it had before this first changed it.

        Returns whether the colour was set.  #>
    param([Parameter(Mandatory = $true)]$Window, [string]$Palette)
    Initialize-SlantWpf
    if ("$env:SLANTUI_NO_CLEAR" -eq '1') { return $false }
    if ($Window.AllowsTransparency) { return $false }
    $handle = Get-SlantWindowHandle $Window
    if ($handle -eq [IntPtr]::Zero) { return $false }
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($handle)
    if ($null -eq $source -or $null -eq $source.CompositionTarget) { return $false }
    $target = $source.CompositionTarget
    $key = $handle.ToInt64()
    $bg = $Window.Background
    $colour = $null
    if ($null -eq $bg) {
        $colour = [System.Windows.Media.ColorConverter]::ConvertFromString((Get-SlantPalette $Palette).Wpf['surface-0'])
    } elseif ($bg -is [System.Windows.Media.SolidColorBrush] -and $bg.Opacity -ge 1) {
        $c = Get-SlantBaseBrushColor $bg
        if ($c.A -eq 255) { $colour = $c }
    }
    if ($null -eq $colour) {
        if ($script:SlantClearWas.ContainsKey($key)) {
            $target.BackgroundColor = $script:SlantClearWas[$key]
            $script:SlantClearWas.Remove($key)
        }
        return $false
    }
    if ($target.BackgroundColor -ne $colour) {
        if (-not $script:SlantClearWas.ContainsKey($key)) { $script:SlantClearWas[$key] = $target.BackgroundColor }
        $target.BackgroundColor = $colour
    }
    return $true
}
# what each window's clear colour was before Set-SlantWindowClear first changed it
$script:SlantClearWas = @{}

function Test-SlantWindowZoomed {
    <#  .SYNOPSIS  Whether Windows has zoomed this window.
        Since November 2026 that is what maximised is. A window carrying the
        frame styles is placed by Windows with its frame past the edge of the
        screen when it zooms, eleven pixels a side at 150 per cent; the window
        procedure answers WM_NCCALCSIZE on a zoomed window with the work area
        of its screen, so the client area is what is in sight and nothing of
        the page is cut. Before, maximised was a state the window kept and
        this was expected to be false.  #>
    param([Parameter(Mandatory = $true)][IntPtr]$Handle)
    Initialize-SlantChrome
    [SlantUI.Chrome]::IsZoomed($Handle)
}

function Get-SlantWindowStyle {
    <#  .SYNOPSIS  The window's style word, for a test that wants to see the
        frame styles are really on.  #>
    param([Parameter(Mandatory = $true)][IntPtr]$Handle)
    Initialize-SlantChrome
    [SlantUI.Chrome]::Style($Handle)
}

function Get-SlantWindowSizes {
    <#  .SYNOPSIS  One line: the style, the window, the client area and the
        zoom state. A dressed window has a client area exactly its own size.  #>
    param([Parameter(Mandatory = $true)][IntPtr]$Handle)
    Initialize-SlantChrome
    [SlantUI.Chrome]::Describe($Handle)
}

function Get-SlantWindowHandle {
    <#  .SYNOPSIS  A window's HWND, or zero before it has one.  #>
    param([Parameter(Mandatory = $true)]$Window)
    Initialize-SlantWpf
    (New-Object System.Windows.Interop.WindowInteropHelper($Window)).Handle
}

function Get-SlantWorkArea {
    <#  .SYNOPSIS  The work area of the screen this window is on, in the
        units WPF lays out in.

        Windows answers in real pixels and WPF counts in its own, so the
        rectangle goes through the window's own device transform. Taking
        the scale off SystemParameters instead is right until the window is
        dragged onto a second screen at another scale.  #>
    param([Parameter(Mandatory = $true)]$Window)
    Initialize-SlantChrome
    $handle = Get-SlantWindowHandle $Window
    $r = [SlantUI.Chrome]::WorkArea($handle)
    $source = $null
    if ($handle -ne [IntPtr]::Zero) {
        $source = [System.Windows.Interop.HwndSource]::FromHwnd($handle)
    }
    if ($null -eq $source -or $null -eq $source.CompositionTarget) {
        return (New-Object System.Windows.Rect $r.Left, $r.Top,
                ($r.Right - $r.Left), ($r.Bottom - $r.Top))
    }
    $m = $source.CompositionTarget.TransformFromDevice
    $a = $m.Transform((New-Object System.Windows.Point $r.Left, $r.Top))
    $z = $m.Transform((New-Object System.Windows.Point $r.Right, $r.Bottom))
    return (New-Object System.Windows.Rect $a.X, $a.Y, ($z.X - $a.X), ($z.Y - $a.Y))
}

# ── the title bar ───────────────────────────────────────────────────────────
# The same parts the stylesheet gives a page, built as elements: the band,
# the brand on the left, the credit line centred in the thin half, a slot an
# application can put its own things in, and the window buttons.

# The glyphs are the ones js/titlebar.js draws, written in the path language
# both renderers read. A rectangle with a round corner is four lines and four
# arcs, which is what an SVG rect with an rx is once it is drawn.
$script:SlantGlyphs = @{
    Minimise = 'M2,6 L10,6'
    Close    = 'M3,3 L9,9 M9,3 L3,9'
    Maximise = 'M3.5,2.5 L8.5,2.5 A1,1 0 0 1 9.5,3.5 L9.5,8.5 A1,1 0 0 1 8.5,9.5 ' +
               'L3.5,9.5 A1,1 0 0 1 2.5,8.5 L2.5,3.5 A1,1 0 0 1 3.5,2.5 Z'
    Restore  = 'M2.8,4.2 L6.8,4.2 A1,1 0 0 1 7.8,5.2 L7.8,9.2 A1,1 0 0 1 6.8,10.2 ' +
               'L2.8,10.2 A1,1 0 0 1 1.8,9.2 L1.8,5.2 A1,1 0 0 1 2.8,4.2 Z ' +
               'M4.6,4.2 L4.6,2.8 A1,1 0 0 1 5.6,1.8 L9.2,1.8 A1,1 0 0 1 10.2,2.8 ' +
               'L10.2,6.4 A1,1 0 0 1 9.2,7.4 L8.8,7.4'
}

function New-SlantWindowButton {
    <#  .SYNOPSIS  One window button: a glyph on a fill that answers the
        pointer faster than it lets go, which is the design's motion rule
        and the same two durations the stylesheet uses.  #>
    param(
        [Parameter(Mandatory = $true)][string]$Glyph,
        [Parameter(Mandatory = $true)][string]$Tip,
        [Parameter(Mandatory = $true)][string]$Ink,
        [Parameter(Mandatory = $true)][string]$Hover,
        [Parameter(Mandatory = $true)][string]$HoverInk,
        [double]$Width = -1, [double]$Height = -1)
    Initialize-SlantWpf
    if ($Width -lt 0) { $Width = [double](Get-SlantMetric 'tbar-button') }
    if ($Height -lt 0) { $Height = [double](Get-SlantMetric 'tbar-thin') }
    $inTime = [double](Get-SlantTokens).Times['t-in'] / 1000
    $outTime = [double](Get-SlantTokens).Times['t-out'] / 1000
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $markup = @"
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
                 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="Button">
  <Border x:Name="fill">
    <Border.Background><SolidColorBrush Color="#00000000"/></Border.Background>
    <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
  </Border>
  <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True">
      <Setter Property="Foreground" Value="$HoverInk"/>
      <Trigger.EnterActions>
        <BeginStoryboard>
          <Storyboard>
            <ColorAnimation Storyboard.TargetName="fill" Storyboard.TargetProperty="Background.Color"
                            To="$Hover" Duration="0:0:$($inTime.ToString('0.000', $inv))">
              <ColorAnimation.EasingFunction><QuadraticEase EasingMode="EaseOut"/></ColorAnimation.EasingFunction>
            </ColorAnimation>
          </Storyboard>
        </BeginStoryboard>
      </Trigger.EnterActions>
      <Trigger.ExitActions>
        <BeginStoryboard>
          <Storyboard>
            <ColorAnimation Storyboard.TargetName="fill" Storyboard.TargetProperty="Background.Color"
                            To="#00000000" Duration="0:0:$($outTime.ToString('0.000', $inv))">
              <ColorAnimation.EasingFunction><QuadraticEase EasingMode="EaseOut"/></ColorAnimation.EasingFunction>
            </ColorAnimation>
          </Storyboard>
        </BeginStoryboard>
      </Trigger.ExitActions>
    </Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
"@
    $button = New-Object System.Windows.Controls.Button
    $button.Width = $Width
    $button.Height = $Height
    $button.ToolTip = $Tip
    $button.Cursor = 'Hand'
    $button.Foreground = New-SlantBrush $Ink
    $button.FocusVisualStyle = $null
    $button.Template = [System.Windows.Markup.XamlReader]::Load(
        (New-Object System.Xml.XmlNodeReader ([xml]$markup)))
    $path = New-Object System.Windows.Shapes.Path
    $path.Data = [System.Windows.Media.Geometry]::Parse($Glyph)
    $path.StrokeThickness = [double](Get-SlantMetric 'tbar-stroke')
    $path.StrokeStartLineCap = 'Round'
    $path.StrokeEndLineCap = 'Round'
    $path.StrokeLineJoin = 'Round'
    $path.Width = [double](Get-SlantMetric 'tbar-glyph')
    $path.Height = $path.Width
    $binding = New-Object System.Windows.Data.Binding 'Foreground'
    $binding.RelativeSource = New-Object System.Windows.Data.RelativeSource ([System.Windows.Data.RelativeSourceMode]::FindAncestor)
    $binding.RelativeSource.AncestorType = [System.Windows.Controls.Button]
    [void]$path.SetBinding([System.Windows.Shapes.Shape]::StrokeProperty, $binding)
    $button.Content = $path
    return $button
}

function New-SlantTitleBar {
    <#  .SYNOPSIS  The title bar as an element, with its parts.

        .PARAMETER Bold  The part of the name drawn in the strong ink, which
                         is usually the application's own word.
        .PARAMETER Name  The rest of it, in the quieter ink.
        .PARAMETER Logo  A path to an image, a brush, or nothing at all, in
                         which case the square is filled with the accent.

        What comes back has Element, Band, Brand, Logo, Name, Credit, Extras
        and Buttons on it. Extras is the slot for an application's own line
        of text or its own small control, next to the window buttons: it is
        the WPF answer to a page putting an element in its own title bar.  #>
    param(
        [string]$Bold = '', [string]$Name = '', $Logo = $null, [string]$Palette,
        [switch]$NoMinimize, [switch]$NoMaximize)
    Initialize-SlantWpf
    $slug = Resolve-SlantSlug $Palette
    $colour = (Get-SlantPalette $slug).Wpf
    $brush = Get-SlantBrushes $slug
    $tokens = Get-SlantTokens
    $tall = [double]$tokens.MetricNumbers['tbar-h']
    $thin = [double]$tokens.MetricNumbers['tbar-thin']
    $radius = [double]$tokens.MetricNumbers['r']
    $roles = $tokens.BandRoles

    $bar = New-Object System.Windows.Controls.Grid
    $bar.Height = $tall
    $bar.Background = $brush['surface-1']
    # The rule in this design is that the pointer says what can be clicked: a
    # hand over anything that answers a click, and nothing over anything that
    # does not. The band answers a click, but to be dragged and to be
    # double-clicked, which is not the same thing, so it says so: an arrow,
    # set on purpose, where saying nothing would leave it to chance. The
    # window buttons on it carry
    # the hand, and so does anything else in this library that is pressed.
    $bar.Cursor = 'Arrow'

    # The band. Its shape is set from the real width of the brand, which is
    # only known after the first layout pass, so Install-SlantWindow asks for
    # it again on every size change.
    $band = New-Object System.Windows.Shapes.Path
    $band.Fill = $brush[(Get-SlantBandRole 'band')]
    $band.IsHitTestVisible = $false
    [void]$bar.Children.Add($band)

    # The brand. The measured element is the border, because the padding is
    # part of where the name ends and the oblique begins. The mark's centre is
    # half the band in and half the band down, as far from the left edge as
    # from the top and the bottom, the same as in layout.css.
    $brand = New-Object System.Windows.Controls.Border
    $brand.HorizontalAlignment = 'Left'
    $brand.VerticalAlignment = 'Stretch'
    $side = [double]$tokens.MetricNumbers['tbar-mark']
    $brand.Padding = New-Object System.Windows.Thickness ($tall / 2 - $side / 2), 0, `
        ([double]$tokens.MetricNumbers['tbar-name-end']), 0
    $brandRow = New-Object System.Windows.Controls.StackPanel
    $brandRow.Orientation = 'Horizontal'
    $brandRow.VerticalAlignment = 'Center'
    $brand.Child = $brandRow

    $mark = New-Object System.Windows.Controls.Border
    $mark.Width = $side
    $mark.Height = $side
    $mark.CornerRadius = New-Object System.Windows.CornerRadius $radius
    $mark.Margin = New-Object System.Windows.Thickness 0, 0, ([double]$tokens.MetricNumbers['tbar-mark-gap']), 0
    $mark.VerticalAlignment = 'Center'
    $mark.Background = $brush['accent']
    $mark.SnapsToDevicePixels = $true
    if ($null -ne $Logo) { Set-SlantLogo -Element $mark -Logo $Logo }
    [void]$brandRow.Children.Add($mark)

    $title = New-Object System.Windows.Controls.TextBlock
    $title.FontFamily = New-Object System.Windows.Media.FontFamily $tokens.Fonts['font-brand']
    $title.FontSize = [double]$tokens.MetricNumbers['fs-brand']
    $title.Foreground = $brush[(Get-SlantBandRole 'name')]
    $title.VerticalAlignment = 'Center'
    $title.TextWrapping = 'NoWrap'
    if ($Bold -ne '') {
        $strong = New-Object System.Windows.Documents.Run $Bold
        $strong.FontWeight = [System.Windows.FontWeight]::FromOpenTypeWeight([int]$tokens.Numbers['w-strong'])
        $strong.Foreground = $brush[(Get-SlantBandRole 'strong')]
        [void]$title.Inlines.Add($strong)
    }
    if ($Name -ne '') { [void]$title.Inlines.Add((New-Object System.Windows.Documents.Run $Name)) }
    [void]$brandRow.Children.Add($title)
    [void]$bar.Children.Add($brand)

    # The credit line, centred on the window inside the thin half of the
    # band. The licence says it stays at this size and keeps this text, and
    # the library is what puts it there. See LICENSE, condition 2.
    $creditHost = New-Object System.Windows.Controls.Grid
    $creditHost.Height = $thin
    $creditHost.VerticalAlignment = 'Top'
    $creditHost.HorizontalAlignment = 'Center'
    $creditHost.IsHitTestVisible = $false
    $credit = New-Object System.Windows.Controls.TextBlock
    $credit.Text = Get-SlantCreditText
    $credit.FontFamily = New-Object System.Windows.Media.FontFamily $tokens.Fonts['font-credit']
    $credit.FontSize = [double]$tokens.MetricNumbers['fs-credit']
    $credit.FontStyle = 'Italic'
    $credit.Foreground = $brush[(Get-SlantBandRole 'credit')]
    $credit.VerticalAlignment = 'Center'
    $credit.TextWrapping = 'NoWrap'
    [void]$creditHost.Children.Add($credit)
    [void]$bar.Children.Add($creditHost)

    # The right hand end of the thin half: the application's own slot, then
    # the window buttons.
    $right = New-Object System.Windows.Controls.StackPanel
    $right.Orientation = 'Horizontal'
    $right.HorizontalAlignment = 'Right'
    $right.VerticalAlignment = 'Top'
    $right.Height = $thin
    $extras = New-Object System.Windows.Controls.StackPanel
    $extras.Orientation = 'Horizontal'
    $extras.VerticalAlignment = 'Center'
    $extras.Margin = New-Object System.Windows.Thickness 0, 0, 10, 0
    [void]$right.Children.Add($extras)

    $buttons = @{}
    if (-not $NoMinimize) {
        $buttons['min'] = New-SlantWindowButton -Glyph $script:SlantGlyphs.Minimise -Tip 'Minimise' `
            -Ink $colour[$roles['glyph']] -Hover $colour[$roles['hover']] -HoverInk $colour[$roles['hover-glyph']] `
            -Height $thin
        [void]$right.Children.Add($buttons['min'])
    }
    if (-not $NoMaximize) {
        $buttons['max'] = New-SlantWindowButton -Glyph $script:SlantGlyphs.Maximise -Tip 'Maximise' `
            -Ink $colour[$roles['glyph']] -Hover $colour[$roles['hover']] -HoverInk $colour[$roles['hover-glyph']] `
            -Height $thin
        [void]$right.Children.Add($buttons['max'])
    }
    # The close button takes the error fill, which is the one place in the
    # design where a status colour is a hover.
    $buttons['close'] = New-SlantWindowButton -Glyph $script:SlantGlyphs.Close -Tip 'Close' `
        -Ink $colour[$roles['glyph']] -Hover $colour[$roles['close']] -HoverInk $colour[$roles['close-glyph']] `
        -Height $thin
    [void]$right.Children.Add($buttons['close'])
    [void]$bar.Children.Add($right)

    return [PSCustomObject]@{
        Element = $bar
        Band    = $band
        Brand   = $brand
        Row     = $brandRow
        Logo    = $mark
        Name    = $title
        Credit  = $credit
        Extras  = $extras
        Right   = $right
        Buttons = $buttons
        Palette = $slug
    }
}

# ── the mark as the way home ────────────────────────────────────────────────
# The same control titlebar.js makes with setBrandAction(), for a window drawn
# in WPF: the mark inside a round disc that is always there to see, one step
# off the band and casting the library's shadow, so it reads as a raised
# control before anybody points at it. Under the pointer it takes the accent
# tint; pressed, it settles and the shadow goes. Three fills and no outline.
#
# The disc gives back exactly the room it takes: 22 + 4 + 4 wide, and the
# margins -4 and 10 make that the 22 + 14 the mark occupied by itself, so the
# mark does not move, the brand keeps its width, and the band is cut to the
# same shape. What pressing it means is the application's; a window that
# registers nothing keeps the plain mark, because a control that answers a
# press nothing listens for is worse than none.

function New-SlantBrandButton {
    <#  .SYNOPSIS  The round button the mark sits in, empty.  #>
    param([string]$Palette)
    Initialize-SlantWpf
    $colour = (Get-SlantPalette (Resolve-SlantSlug $Palette)).Wpf
    $inTime = [double](Get-SlantTokens).Times['t-in'] / 1000
    $outTime = [double](Get-SlantTokens).Times['t-out'] / 1000
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $tIn = $inTime.ToString('0.000', $inv)
    $tOut = $outTime.ToString('0.000', $inv)
    # the shadow's colour and its alpha apart: an effect takes its strength
    # from Opacity and draws the colour whole
    $ombra = [System.Windows.Media.ColorConverter]::ConvertFromString("$($colour[(Get-SlantBandRole 'lift')])")
    $ombraRgb = '#FF{0:X2}{1:X2}{2:X2}' -f $ombra.R, $ombra.G, $ombra.B
    $ombraA = ($ombra.A / 255.0).ToString('0.###', $inv)
    $rest = $colour[(Get-SlantBandRole 'disc')]
    $hover = $colour[(Get-SlantBandRole 'disc-hover')]
    $down = $colour[(Get-SlantBandRole 'disc-down')]
    # the mark and a ring round it; the lift is the page's box-shadow, the
    # same number as a blur radius, the way the loading screen takes --blur
    $ring = [double](Get-SlantMetric 'tbar-ring')
    $disc = [double](Get-SlantMetric 'tbar-mark') + 2 * $ring
    $gap = [double](Get-SlantMetric 'tbar-mark-gap')
    $half = ($disc / 2).ToString($inv)
    $discText = $disc.ToString($inv)
    $liftBlur = ([double](Get-SlantMetric 'tbar-lift-blur')).ToString($inv)
    $lift = ([double](Get-SlantMetric 'tbar-lift')).ToString($inv)
    # The shadow is cast by a disc of its own under the one that changes
    # colour: an effect on the disc itself would shadow the mark inside it
    # too, and the mark would sit on the disc like a sticker.
    $markup = @"
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
                 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="Button">
  <Grid Width="$discText" Height="$discText">
    <Border x:Name="lift" CornerRadius="$half" Background="$rest">
      <Border.Effect>
        <DropShadowEffect Color="$ombraRgb" Opacity="$ombraA" BlurRadius="$liftBlur" ShadowDepth="$lift" Direction="270"/>
      </Border.Effect>
    </Border>
    <Border x:Name="disc" CornerRadius="$half">
      <Border.Background><SolidColorBrush Color="$rest"/></Border.Background>
    </Border>
    <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
  </Grid>
  <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True">
      <Trigger.EnterActions>
        <BeginStoryboard>
          <Storyboard>
            <ColorAnimation Storyboard.TargetName="disc" Storyboard.TargetProperty="Background.Color"
                            To="$hover" Duration="0:0:$tIn"/>
          </Storyboard>
        </BeginStoryboard>
      </Trigger.EnterActions>
      <Trigger.ExitActions>
        <BeginStoryboard>
          <Storyboard>
            <ColorAnimation Storyboard.TargetName="disc" Storyboard.TargetProperty="Background.Color"
                            To="$rest" Duration="0:0:$tOut"/>
          </Storyboard>
        </BeginStoryboard>
      </Trigger.ExitActions>
    </Trigger>
    <Trigger Property="IsPressed" Value="True">
      <Trigger.EnterActions>
        <BeginStoryboard>
          <Storyboard>
            <ColorAnimation Storyboard.TargetName="disc" Storyboard.TargetProperty="Background.Color"
                            To="$down" Duration="0:0:$tIn"/>
            <DoubleAnimation Storyboard.TargetName="lift" Storyboard.TargetProperty="Effect.Opacity"
                             To="0" Duration="0:0:$tIn"/>
          </Storyboard>
        </BeginStoryboard>
      </Trigger.EnterActions>
      <Trigger.ExitActions>
        <BeginStoryboard>
          <Storyboard>
            <ColorAnimation Storyboard.TargetName="disc" Storyboard.TargetProperty="Background.Color"
                            To="$hover" Duration="0:0:$tOut"/>
            <DoubleAnimation Storyboard.TargetName="lift" Storyboard.TargetProperty="Effect.Opacity"
                             To="$ombraA" Duration="0:0:$tOut"/>
          </Storyboard>
        </BeginStoryboard>
      </Trigger.ExitActions>
    </Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
"@
    $button = New-Object System.Windows.Controls.Button
    $button.Width = $disc
    $button.Height = $disc
    $button.Margin = New-Object System.Windows.Thickness (-$ring), (-$ring), ($gap - $ring), (-$ring)
    $button.VerticalAlignment = 'Center'
    $button.Cursor = 'Hand'
    $button.FocusVisualStyle = $null
    $button.Template = [System.Windows.Markup.XamlReader]::Load(
        (New-Object System.Xml.XmlNodeReader ([xml]$markup)))
    return $button
}

function Set-SlantBrandAction {
    <#  .SYNOPSIS  Make the mark on the band a button, or a mark again.

        .PARAMETER Chrome  What Install-SlantWindow returned.
        .PARAMETER Action  A scriptblock, run with nothing when the mark is
                           pressed. Nothing takes the button away and puts
                           the plain mark back.
        .PARAMETER Hint    The tooltip, in the application's own words: the
                           library knows there is a mark on the band, not
                           what is behind it. Call again with a new hint when
                           the language changes.

        .EXAMPLE
            $chrome.SetBrandAction({ Go-Home }, 'Back to the list')

        .OUTPUTS  The button, or nothing when there is none.  #>
    param([Parameter(Mandatory = $true)]$Chrome, $Action = $null, [string]$Hint = '')
    Initialize-SlantWpf
    $mark = $Chrome.Logo
    $btn = $Chrome.BrandButton
    if ($null -eq $Action) {
        if ($null -ne $btn) {
            $row = $btn.Parent
            $i = $row.Children.IndexOf($btn)
            $btn.Content = $null
            $row.Children.RemoveAt($i)
            $mark.Margin = New-Object System.Windows.Thickness 0, 0, 14, 0
            $row.Children.Insert($i, $mark)
            $Chrome.BrandButton = $null
        }
        $Chrome.BrandAction = $null
        return $null
    }
    if ($null -eq $btn) {
        $row = $mark.Parent
        $i = $row.Children.IndexOf($mark)
        $row.Children.RemoveAt($i)
        $btn = New-SlantBrandButton -Palette $Chrome.Palette
        $mark.Margin = New-Object System.Windows.Thickness 0
        $btn.Content = $mark
        $row.Children.Insert($i, $btn)
        $me = $Chrome
        # One handler for the life of the button, which runs whatever is
        # registered now: registering again replaces the action, it does not
        # stack a second one. A throw inside a WPF handler closes the window,
        # so it is caught and written down instead.
        $btn.add_Click({
            if ($null -eq $me.BrandAction) { return }
            try { & $me.BrandAction } catch { Write-SlantNote "the mark's action failed: $($_.Exception.Message)" }
        }.GetNewClosure())
        $Chrome.BrandButton = $btn
    }
    $Chrome.BrandAction = $Action
    $btn.ToolTip = $(if ("$Hint") { "$Hint" } else { $null })
    return $btn
}

$script:SlantVectorCache = @{}

# ── plain SVG, read as drawings ─────────────────────────────────────────────
# Enough of SVG to draw a flag, an icon or a logo, and no more: shapes, groups,
# transforms, inherited paint. No <use>, no gradients, no clip paths, no CSS.
# What it does cover it covers properly, because the alternative is a picture:
# a drawing is redrawn at whatever size is asked for, and a picture is not.
#
# The syntax of the d attribute is the syntax Geometry.Parse takes, which is
# why no path parser is needed here. The rest of the shapes are written out as
# geometries of their own, and a group becomes a DrawingGroup, which is where
# transform and opacity belong.

function ConvertTo-SlantSvgNumber([string]$v, [double]$fallback = 0.0) {
    if (-not "$v") { return $fallback }
    $m = [regex]::Match("$v", '^\s*(-?[\d.]+(?:[eE][-+]?\d+)?)')
    if (-not $m.Success) { return $fallback }
    try { return [double]::Parse($m.Groups[1].Value, [System.Globalization.CultureInfo]::InvariantCulture) }
    catch { return $fallback }
}

function ConvertTo-SlantSvgTransform([string]$spec) {
    <#  .SYNOPSIS  An SVG transform list as one WPF matrix.

        translate, scale, rotate, skewX, skewY and matrix, applied left to
        right as SVG applies them. Anything else is skipped instead of being
        guessed at.  #>
    Initialize-SlantWpf
    $m = New-Object System.Windows.Media.Matrix
    if (-not "$spec") { return $null }
    foreach ($pezzo in [regex]::Matches("$spec", '([a-zA-Z]+)\s*\(([^)]*)\)')) {
        $nome = $pezzo.Groups[1].Value.ToLower()
        $n = @(([regex]::Matches($pezzo.Groups[2].Value, '-?[\d.]+(?:[eE][-+]?\d+)?')) |
               ForEach-Object { ConvertTo-SlantSvgNumber $_.Value })
        $t = New-Object System.Windows.Media.Matrix
        switch ($nome) {
            'translate' { $t.Translate($n[0], $(if ($n.Count -gt 1) { $n[1] } else { 0.0 })) }
            'scale'     { $t.Scale($n[0], $(if ($n.Count -gt 1) { $n[1] } else { $n[0] })) }
            'rotate'    {
                if ($n.Count -ge 3) { $t.RotateAt($n[0], $n[1], $n[2]) } else { $t.Rotate($n[0]) }
            }
            'skewx'     { $t.Skew($n[0], 0.0) }
            'skewy'     { $t.Skew(0.0, $n[0]) }
            'matrix'    {
                if ($n.Count -ge 6) {
                    $t = New-Object System.Windows.Media.Matrix($n[0], $n[1], $n[2], $n[3], $n[4], $n[5])
                }
            }
            default { continue }
        }
        $m = [System.Windows.Media.Matrix]::Multiply($t, $m)
    }
    if ($m.IsIdentity) { return $null }
    return (New-Object System.Windows.Media.MatrixTransform($m))
}

function Get-SlantSvgBrush([string]$spec, [double]$opacity, $bc) {
    <#  .SYNOPSIS  A brush from a paint value. "#a>#b" is a diagonal gradient,
        which is how a two-colour mark is tinted without a second file.  #>
    if (-not "$spec" -or "$spec" -eq 'none') { return $null }
    try {
        $b = $null
        if ("$spec" -match '>') {
            $parti = @("$spec" -split '>' | Where-Object { "$_".Trim() })
            $g = New-Object System.Windows.Media.LinearGradientBrush
            $g.StartPoint = New-Object System.Windows.Point(0, 0)
            $g.EndPoint = New-Object System.Windows.Point(1, 1)
            for ($i = 0; $i -lt $parti.Count; $i++) {
                $off = $(if ($parti.Count -le 1) { 0.0 } else { $i / ($parti.Count - 1.0) })
                $col = ([System.Windows.Media.SolidColorBrush]$bc.ConvertFromString($parti[$i].Trim())).Color
                [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop($col, $off)))
            }
            $b = $g
        } else {
            $b = $bc.ConvertFromString("$spec")
        }
        if ($null -ne $b -and $opacity -lt 0.999) { $b.Opacity = [Math]::Max(0.0, $opacity) }
        if ($null -ne $b -and $b.CanFreeze) { $b.Freeze() }
        return $b
    } catch { return $null }
}

function Get-SlantSvgGeometry($nodo) {
    <#  .SYNOPSIS  The geometry of one SVG shape, or nothing for a tag this
        reader does not draw.  #>
    $nome = "$($nodo.LocalName)".ToLower()
    $a = {
        param([string]$k)
        $v = $nodo.GetAttribute($k)
        return "$v"
    }
    switch ($nome) {
        'path' {
            $d = & $a 'd'
            if (-not $d) { return $null }
            # F0 is evenodd and F1 is nonzero: WPF says it at the head of the
            # data, which saves touching the geometry afterwards
            $rule = & $a 'fill-rule'
            $pref = $(if ($rule -eq 'evenodd') { 'F0 ' } else { 'F1 ' })
            try { return [System.Windows.Media.Geometry]::Parse($pref + $d) } catch { return $null }
        }
        'rect' {
            $w = ConvertTo-SlantSvgNumber (& $a 'width')
            $h = ConvertTo-SlantSvgNumber (& $a 'height')
            if ($w -le 0 -or $h -le 0) { return $null }
            $r = New-Object System.Windows.Rect((ConvertTo-SlantSvgNumber (& $a 'x')),
                                                (ConvertTo-SlantSvgNumber (& $a 'y')), $w, $h)
            $rx = ConvertTo-SlantSvgNumber (& $a 'rx')
            $ry = ConvertTo-SlantSvgNumber (& $a 'ry') $rx
            return (New-Object System.Windows.Media.RectangleGeometry($r, $rx, $ry))
        }
        'circle' {
            $rr = ConvertTo-SlantSvgNumber (& $a 'r')
            if ($rr -le 0) { return $null }
            $c = New-Object System.Windows.Point((ConvertTo-SlantSvgNumber (& $a 'cx')),
                                                 (ConvertTo-SlantSvgNumber (& $a 'cy')))
            return (New-Object System.Windows.Media.EllipseGeometry($c, $rr, $rr))
        }
        'ellipse' {
            $rx = ConvertTo-SlantSvgNumber (& $a 'rx')
            $ry = ConvertTo-SlantSvgNumber (& $a 'ry')
            if ($rx -le 0 -or $ry -le 0) { return $null }
            $c = New-Object System.Windows.Point((ConvertTo-SlantSvgNumber (& $a 'cx')),
                                                 (ConvertTo-SlantSvgNumber (& $a 'cy')))
            return (New-Object System.Windows.Media.EllipseGeometry($c, $rx, $ry))
        }
        'line' {
            $p0 = New-Object System.Windows.Point((ConvertTo-SlantSvgNumber (& $a 'x1')),
                                                  (ConvertTo-SlantSvgNumber (& $a 'y1')))
            $p1 = New-Object System.Windows.Point((ConvertTo-SlantSvgNumber (& $a 'x2')),
                                                  (ConvertTo-SlantSvgNumber (& $a 'y2')))
            return (New-Object System.Windows.Media.LineGeometry($p0, $p1))
        }
        { $_ -eq 'polygon' -or $_ -eq 'polyline' } {
            $n = @(([regex]::Matches((& $a 'points'), '-?[\d.]+(?:[eE][-+]?\d+)?')) |
                   ForEach-Object { ConvertTo-SlantSvgNumber $_.Value })
            if ($n.Count -lt 4) { return $null }
            $d = "M $($n[0]),$($n[1])"
            for ($i = 2; $i + 1 -lt $n.Count; $i += 2) { $d += " L $($n[$i]),$($n[$i + 1])" }
            if ($nome -eq 'polygon') { $d += " Z" }
            $rule = & $a 'fill-rule'
            $pref = $(if ($rule -eq 'evenodd') { 'F0 ' } else { 'F1 ' })
            try { return [System.Windows.Media.Geometry]::Parse($pref + $d) } catch { return $null }
        }
    }
    return $null
}

function Add-SlantSvgNode($nodo, $ospite, $eredita, [string]$Tint, $bc) {
    <#  .SYNOPSIS  Walk one element and hang what it draws on the host group.

        Paint is inherited the way SVG inherits it: an attribute on a group
        holds for the shapes inside unless one of them says otherwise. Groups
        become DrawingGroups, which is where a transform and a group opacity
        can live without being applied to each shape by hand.  #>
    foreach ($figlio in $nodo.ChildNodes) {
        if ($figlio.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
        $nome = "$($figlio.LocalName)".ToLower()
        if ($nome -in @('defs', 'clippath', 'mask', 'style', 'title', 'desc', 'metadata',
                        'lineargradient', 'radialgradient', 'filter', 'symbol', 'use',
                        'text', 'tspan', 'switch', 'animate', 'script')) { continue }

        $mio = @{}
        foreach ($k in $eredita.Keys) { $mio[$k] = $eredita[$k] }
        foreach ($k in @('fill', 'fill-rule', 'fill-opacity', 'stroke', 'stroke-width',
                         'stroke-opacity', 'opacity')) {
            $v = "$($figlio.GetAttribute($k))"
            if ($v) { $mio[$k] = $v }
        }
        $trasf = ConvertTo-SlantSvgTransform "$($figlio.GetAttribute('transform'))"

        if ($nome -eq 'g' -or $nome -eq 'svg' -or $nome -eq 'a') {
            $dentro = New-Object System.Windows.Media.DrawingGroup
            if ($trasf) { $dentro.Transform = $trasf }
            $op = ConvertTo-SlantSvgNumber "$($figlio.GetAttribute('opacity'))" 1.0
            if ($op -lt 0.999) {
                $dentro.Opacity = $op
                $mio.Remove('opacity')      # already applied to the group
            }
            Add-SlantSvgNode $figlio $dentro $mio $Tint $bc
            if ($dentro.Children.Count -gt 0) { [void]$ospite.Children.Add($dentro) }
            continue
        }

        $geo = Get-SlantSvgGeometry $figlio
        if ($null -eq $geo) { continue }
        # Geometry.Parse hands back a frozen geometry for the simple cases, and
        # a frozen one refuses every change without a word about which: the
        # error reads as the path data being read-only
        if ($geo.IsFrozen) { $geo = $geo.Clone() }
        # fill-rule can be inherited from a group, and Geometry.Parse only saw
        # the shape's own attribute
        if (-not "$($figlio.GetAttribute('fill-rule'))" -and "$($mio['fill-rule'])" -eq 'evenodd' -and
            $geo -is [System.Windows.Media.PathGeometry]) {
            $geo.FillRule = 'EvenOdd'
        }
        if ($trasf) { $geo.Transform = $trasf }

        $fill = "$($mio['fill'])"
        # a monochrome icon declares no colour at all: the tint is used when one
        # was given, and the SVG default of black when it was not
        if (-not $fill -or $fill -eq 'currentColor') { $fill = $(if ($Tint) { $Tint } else { 'black' }) }
        $op = (ConvertTo-SlantSvgNumber "$($mio['opacity'])" 1.0) *
              (ConvertTo-SlantSvgNumber "$($mio['fill-opacity'])" 1.0)

        $dis = New-Object System.Windows.Media.GeometryDrawing
        $dis.Geometry = $geo
        $dis.Brush = Get-SlantSvgBrush $fill $op $bc
        $stroke = "$($mio['stroke'])"
        if ($stroke -and $stroke -ne 'none') {
            $sop = (ConvertTo-SlantSvgNumber "$($mio['opacity'])" 1.0) *
                   (ConvertTo-SlantSvgNumber "$($mio['stroke-opacity'])" 1.0)
            $pen = Get-SlantSvgBrush $stroke $sop $bc
            if ($pen) {
                $sw = ConvertTo-SlantSvgNumber "$($mio['stroke-width'])" 1.0
                $dis.Pen = New-Object System.Windows.Media.Pen($pen, $sw)
            }
        }
        if ($null -ne $dis.Brush -or $null -ne $dis.Pen) { [void]$ospite.Children.Add($dis) }
    }
}

function New-SlantVectorImage {
    <#  .SYNOPSIS  Read a plain SVG into a frozen drawing.

        Shapes, groups, transforms and inherited paint; no <use>, no gradients
        defined in <defs>, no clip paths, no CSS. Those are the parts of the
        format a design system does not need, and leaving them out is what
        keeps this a hundred lines instead of a library.

        Why it matters. A logo shipped as a PNG is drawn at one size and scaled
        to every other: on the splash, where the brand sits at 68 points inside
        the ring, a 1385 pixel master is squeezed down by the graphics card and
        the edges go soft. Read as drawings it is drawn at the size asked for,
        which also means a screenshot at three times the scale is redrawn
        instead of blown up.

        What comes back is frozen, so it can be handed to another thread: the
        splash draws on one of its own, and a frozen Freezable is the one kind
        of drawing that crosses.

        .PARAMETER Path   The .svg file.
        .PARAMETER Tint   A colour for a monochrome icon that declares none.
                          "#4285F4>#9B72CB" gives a diagonal gradient.
        .OUTPUTS  A DrawingImage, or nothing when the file cannot be read.  #>
    param([Parameter(Mandatory = $true)][string]$Path, [string]$Tint = "")
    Initialize-SlantWpf
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $stamp = ""
    try {
        $f = Get-Item -LiteralPath $Path
        $stamp = "$($f.Length)|$($f.LastWriteTimeUtc.Ticks)"
    } catch { }
    $key = "$Path|$Tint|$stamp"
    if ($script:SlantVectorCache.ContainsKey($key)) { return $script:SlantVectorCache[$key] }

    $doc = New-Object System.Xml.XmlDocument
    $doc.XmlResolver = $null          # no network, no local entity lookups
    try { $doc.Load($Path) } catch { return $null }
    $radice = $doc.DocumentElement
    if ($null -eq $radice) { return $null }

    # the viewBox is the space the shapes are drawn in: it gives the aspect and
    # the clip, so nothing spills outside the rectangle it declares
    $vb = @(([regex]::Matches("$($radice.GetAttribute('viewBox'))", '-?[\d.]+(?:[eE][-+]?\d+)?')) |
            ForEach-Object { ConvertTo-SlantSvgNumber $_.Value })
    if ($vb.Count -lt 4) {
        $vb = @(0.0, 0.0, (ConvertTo-SlantSvgNumber "$($radice.GetAttribute('width'))"),
                (ConvertTo-SlantSvgNumber "$($radice.GetAttribute('height'))"))
    }
    if ($vb[2] -le 0 -or $vb[3] -le 0) { return $null }

    $bc = New-Object System.Windows.Media.BrushConverter
    $gruppo = New-Object System.Windows.Media.DrawingGroup
    $eredita = @{}
    foreach ($k in @('fill', 'fill-rule', 'fill-opacity', 'stroke', 'stroke-width',
                     'stroke-opacity', 'opacity')) {
        $v = "$($radice.GetAttribute($k))"
        if ($v) { $eredita[$k] = $v }
    }
    Add-SlantSvgNode $radice $gruppo $eredita $Tint $bc
    if ($gruppo.Children.Count -eq 0) { return $null }

    $box = New-Object System.Windows.Rect($vb[0], $vb[1], $vb[2], $vb[3])
    $gruppo.ClipGeometry = New-Object System.Windows.Media.RectangleGeometry($box)
    $gruppo.Freeze()
    $img = New-Object System.Windows.Media.DrawingImage($gruppo)
    $img.Freeze()
    $script:SlantVectorCache[$key] = $img
    return $img
}

function Get-SlantArtSource {
    <#  .SYNOPSIS  An image source for a path, vector whenever there is one.

        A caller passes the file it has. If that is an SVG, or if an SVG of the
        same name sits beside it, the drawing is read from there; a raster is
        decoded only when there is no vector to read. An application gains the
        sharp version by dropping a .svg next to its .png and changing nothing
        else.  #>
    param([string]$Path, [string]$Tint = "")
    Initialize-SlantWpf
    if (-not "$Path") { return $null }
    $svg = ""
    if ([System.IO.Path]::GetExtension("$Path") -eq '.svg') { $svg = "$Path" }
    else {
        $twin = [System.IO.Path]::ChangeExtension("$Path", '.svg')
        if ($twin -and (Test-Path -LiteralPath $twin)) { $svg = $twin }
    }
    if ($svg) {
        $img = New-SlantVectorImage -Path $svg -Tint $Tint
        if ($img) { return $img }
    }
    if (-not (Test-Path -LiteralPath "$Path")) { return $null }
    try {
        return [System.Windows.Media.Imaging.BitmapFrame]::Create(
            (New-Object Uri ((Resolve-Path -LiteralPath "$Path").ProviderPath)), 'None', 'OnLoad')
    } catch { return $null }
}

function Set-SlantLogo {
    <#  .SYNOPSIS  Fill the brand square with an image, a brush, or leave the
        accent behind when the file is not there.  #>
    param([Parameter(Mandatory = $true)]$Element, [Parameter(Mandatory = $true)]$Logo)
    Initialize-SlantWpf
    try {
        if ($Logo -is [System.Windows.Media.Brush]) { $Element.Background = $Logo; return }
        $source = $null
        if ($Logo -is [System.Windows.Media.ImageSource]) { $source = $Logo }
        else { $source = Get-SlantArtSource -Path "$Logo" }
        if ($null -eq $source) { return }
        $fill = New-Object System.Windows.Media.ImageBrush
        $fill.ImageSource = $source
        # A photograph fills the square and is cropped to it; a drawing is a
        # mark with nothing around it, and cropping one takes a slice off the
        # mark itself. The brand here is taller than it is wide, so
        # UniformToFill would eat the top and the bottom of it.
        $fill.Stretch = $(if ($source -is [System.Windows.Media.DrawingImage]) { 'Uniform' } else { 'UniformToFill' })
        $Element.Background = $fill
    } catch { }
}

# ── the window, assembled ───────────────────────────────────────────────────
# Maximised is a state this object keeps, not a zoom.
#
# Windows places a zoomed window that carries the frame styles with its frame
# past the edge of the screen, eleven pixels a side at 150 per cent, and it
# keeps it there: the proposed size is asked for and ignored, moving the
# zoomed window is accepted and undone, and dropping the resize style first
# changes nothing. For a window whose client area is the whole window that is
# eleven pixels of the page cut off on every side. So the window is never
# zoomed. It animates onto the work area and remembers that it did, Win+Up,
# Win+Down and the taskbar menu arrive as system commands and are answered
# here, and a zoom Windows manages to do anyway is undone the moment WPF
# reports it.

# ── the strip under the thin half of the band ───────────────────────────────
# Under the thin half the bar's own box shows, and it has no colour of its
# own there: it takes whatever is under the bar, so the page reads as reaching
# up under the band and the band reads as thin. It is the rule js/titlebar.js
# keeps for the web; until November 2026 this half painted surface-1 there
# (#101013) above a page in surface-0 (#0D0D0F), and the band looked two rows
# tall, a thin one and a grey one under it.
#
# The colour under a point is read the way elementsFromPoint is read on the
# web: every element hit there, front to back, each one's own fill with its
# alpha taken down by its opacity and every ancestor's, laid one under the
# other until the result is opaque, and the window's own background last.
function Get-SlantFillUnder($Root, [System.Windows.Point]$At, $Skip, $Ground) {
    $hits = New-Object System.Collections.ArrayList
    $cb = [System.Windows.Media.HitTestResultCallback]{
        param($r)
        [void]$hits.Add($r.VisualHit)
        return [System.Windows.Media.HitTestResultBehavior]::Continue
    }.GetNewClosure()
    try {
        [System.Windows.Media.VisualTreeHelper]::HitTest($Root, $null, $cb,
            (New-Object System.Windows.Media.PointHitTestParameters($At)))
    } catch { }
    $r = 0.0; $g = 0.0; $b = 0.0; $a = 0.0
    foreach ($v in $hits) {
        if ($a -ge 0.999) { break }
        if ($null -ne $Skip -and (Test-SlantVisualAncestor $v $Skip)) { continue }
        $fill = $null
        try {
            if ($v -is [System.Windows.Controls.Panel] -or $v -is [System.Windows.Controls.Border] -or
                $v -is [System.Windows.Controls.Control]) { $fill = $v.Background }
        } catch { }
        if ($fill -isnot [System.Windows.Media.SolidColorBrush]) { continue }
        $c = $fill.Color
        $al = ($c.A / 255.0) * $fill.Opacity
        $n = $v
        while ($null -ne $n -and $al -gt 0) {
            try { $al *= [double]$n.Opacity } catch { }
            if ([object]::ReferenceEquals($n, $Root)) { break }
            $n = [System.Windows.Media.VisualTreeHelper]::GetParent($n)
        }
        if ($al -le 0) { continue }
        $k = (1.0 - $a) * $al
        $r += $c.R * $k; $g += $c.G * $k; $b += $c.B * $k; $a += $k
    }
    if ($a -lt 0.999 -and $Ground -is [System.Windows.Media.SolidColorBrush]) {
        $c = $Ground.Color
        $k = (1.0 - $a) * ($c.A / 255.0)
        $r += $c.R * $k; $g += $c.G * $k; $b += $c.B * $k; $a += $k
    }
    if ($a -le 0) { return [System.Windows.Media.Colors]::Transparent }
    return [System.Windows.Media.Color]::FromArgb([byte][Math]::Round(255 * [Math]::Min(1.0, $a)),
        [byte][Math]::Round($r / $a), [byte][Math]::Round($g / $a), [byte][Math]::Round($b / $a))
}

function Install-SlantWindow {
    <#  .SYNOPSIS  Dress a WPF window in this design's chrome.

        The window loses its Windows frame and gains the oblique band as its
        title bar. Whatever was inside it moves down one row and is not
        touched, so an application keeps its own layout and its own icon.

        .PARAMETER Window   The System.Windows.Window to dress.
        .PARAMETER Bold     The strong part of the name, usually one word.
        .PARAMETER Name     The rest of the name, in the quieter ink.
        .PARAMETER Logo     A path to an image, a brush, or nothing.
        .PARAMETER Palette  A palette slug. The default palette otherwise.
        .PARAMETER StateMs  How long Animate takes to move the window by hand.
                            Zero for no animation at all. Maximise and restore
                            are the system's and do not read it. A window that
                            turns out not to be able to keep up finishes the
                            move at once by itself, so this rarely needs
                            setting.
        .PARAMETER SlowMs   A frame slower than this, twice running, ends the
                            animation early. 40 ms is under thirty frames a
                            second, which is where a move stops reading as
                            one and starts reading as steps.

        .EXAMPLE
            $chrome = Install-SlantWindow -Window $w -Bold 'My' -Name ' App'
            $chrome.SetStatus('ready')
            $chrome.OnMaximized = { param($on) Save-Pref 'maximised' $on }
            # freeze what would rewrap under the hand, and let it settle once
            $chrome.OnSizing = { param($active) $view.FreezeText($active) }  #>
    param(
        [Parameter(Mandatory = $true)]$Window,
        [string]$Bold = '',
        [string]$Name = '',
        $Logo = $null,
        [string]$Palette,
        [switch]$NoMinimize,
        [switch]$NoMaximize,
        [int]$StateMs = 240,
        [int]$SlowMs = 40,
        [int]$Border = -1,
        [int]$Corner = -1)

    Initialize-SlantChrome
    $slug = Resolve-SlantSlug $Palette
    $brush = Get-SlantBrushes $slug
    $bar = New-SlantTitleBar -Bold $Bold -Name $Name -Logo $Logo -Palette $slug `
        -NoMinimize:$NoMinimize -NoMaximize:$NoMaximize

    $resizable = ($Window.ResizeMode -ne 'NoResize')
    $Window.WindowStyle = 'None'
    $Window.AllowsTransparency = $false
    if ($resizable) { $Window.ResizeMode = 'CanResize' }
    if ($null -eq $Window.Background) { $Window.Background = $brush['surface-0'] }

    # The application's content moves into the second row. A window holds one
    # child, so it has to let go of it first.
    $inside = $Window.Content
    $Window.Content = $null
    $shell = New-Object System.Windows.Controls.Grid
    $top = New-Object System.Windows.Controls.RowDefinition
    $top.Height = 'Auto'
    $rest = New-Object System.Windows.Controls.RowDefinition
    [void]$shell.RowDefinitions.Add($top)
    [void]$shell.RowDefinitions.Add($rest)
    [void]$shell.Children.Add($bar.Element)
    [System.Windows.Controls.Grid]::SetRow($bar.Element, 0)
    if ($null -ne $inside) {
        $body = $inside
        if (-not ($inside -is [System.Windows.UIElement])) {
            $body = New-Object System.Windows.Controls.ContentControl
            $body.Content = $inside
        }
        [void]$shell.Children.Add($body)
        [System.Windows.Controls.Grid]::SetRow($body, 1)
    }
    $Window.Content = $shell

    $chrome = [PSCustomObject]@{
        Window     = $Window
        Element    = $bar.Element
        Band       = $bar.Band
        Brand      = $bar.Brand
        Logo       = $bar.Logo
        Name       = $bar.Name
        Credit     = $bar.Credit
        Extras     = $bar.Extras
        Buttons    = $bar.Buttons
        Body       = $shell
        Status     = $null
        Palette    = $slug
        Brushes    = $brush
        Handle     = [IntPtr]::Zero
        Maximized  = $false
        NormalRect = New-Object System.Windows.Rect 0, 0, 0, 0
        Anim       = $null
        Busy       = $false
        Device     = $null
        OnSizing   = $null
        StateMs    = $StateMs
        SlowMs     = $SlowMs
        Border     = $Border
        Corner     = $Corner
        Resizable  = $resizable
        OnMaximized = $null
        BrandButton = $null
        BrandAction = $null
        # the splash holds the strip while the window is empty (Show-SlantSplash):
        # a colour measured then goes to the one it will hand back
        HeldStrip  = $null
        StripTimer = $null
        StripColours = ''
        # what is told when the window's background changes, so the clear
        # colour follows it; taken off when the window closes
        ClearWatch = $null
    }

    # Before anything is measured the strip has the window's own colour, which
    # is the stage's: the fill New-SlantTitleBar gives a bar of its own is the
    # step rail's, and in a window with no rail that is a grey line.
    if ($Window.Background -is [System.Windows.Media.Brush]) { $bar.Element.Background = $Window.Background }

    $chrome | Add-Member -MemberType ScriptMethod -Name PaintStrip -Value {
        <#  Read what is under the bar and paint the strip with it. One colour
            is a fill; several are hard stops at the edges between them,
            found to half a pixel. Called on its own after the first frame and
            after every change of size; an application that repaints what is
            under the bar calls it too.  #>
        try {
            $sh = $this.Body; $el = $this.Element
            $w = $sh.ActualWidth
            if ($w -le 0 -or $el.ActualHeight -le 0) { return }
            $y = $el.ActualHeight + 0.5
            if ($y -ge $sh.ActualHeight) { return }
            $terra = $this.Window.Background
            $io = $this
            $leggi = { param([double]$x) "$(Get-SlantFillUnder $io.Body (New-Object System.Windows.Point($x, $y)) $io.Element $terra)" }
            $da = [Math]::Max(0.5, [Math]::Min($w - 1, $this.Brand.ActualWidth))
            $ultimo = $w - 1
            $colore = & $leggi $da
            $tratti = New-Object System.Collections.ArrayList
            [void]$tratti.Add(@($colore, 0.0))
            # three readings first: a page with one colour under the bar,
            # which is almost every page, costs three hit tests
            $meta = & $leggi (($da + $ultimo) / 2)
            $fondo = & $leggi $ultimo
            if ($meta -ne $colore -or $fondo -ne $colore) {
                $x0 = $da
                for ($x = $da + 32; $x0 -lt $ultimo; $x += 32) {
                    $x1 = [Math]::Min($x, $ultimo)
                    $c = & $leggi $x1
                    if ($c -ne $colore) {
                        $lo = $x0; $hi = $x1
                        while ($hi - $lo -gt 0.5) {
                            $mid = ($lo + $hi) / 2
                            if ((& $leggi $mid) -eq $colore) { $lo = $mid } else { $hi = $mid }
                        }
                        $colore = & $leggi $hi
                        [void]$tratti.Add(@($colore, [Math]::Round($hi)))
                        $x0 = $hi; $x = $hi
                        continue
                    }
                    $x0 = $x1
                }
            }
            $firma = (@($tratti | ForEach-Object { "$($_[0])@$($_[1])" }) -join ';') + "|$([Math]::Round($w))"
            if ($firma -eq $this.StripColours) { return }
            $this.StripColours = $firma
            $conv = [System.Windows.Media.ColorConverter]
            if ($tratti.Count -eq 1) {
                $pennello = New-Object System.Windows.Media.SolidColorBrush($conv::ConvertFromString("$($tratti[0][0])"))
            } else {
                $pennello = New-Object System.Windows.Media.LinearGradientBrush
                $pennello.MappingMode = 'Absolute'
                $pennello.StartPoint = New-Object System.Windows.Point(0, 0)
                $pennello.EndPoint = New-Object System.Windows.Point($w, 0)
                for ($i = 0; $i -lt $tratti.Count; $i++) {
                    $cc = $conv::ConvertFromString("$($tratti[$i][0])")
                    $inizio = [double]$tratti[$i][1] / $w
                    $fine = $(if ($i + 1 -lt $tratti.Count) { [double]$tratti[$i + 1][1] / $w } else { 1.0 })
                    [void]$pennello.GradientStops.Add((New-Object System.Windows.Media.GradientStop($cc, $inizio)))
                    [void]$pennello.GradientStops.Add((New-Object System.Windows.Media.GradientStop($cc, $fine)))
                }
            }
            if ($pennello.CanFreeze) { $pennello.Freeze() }
            if ($null -ne $this.HeldStrip) { $this.HeldStrip.Was = $pennello }
            else { $el.Background = $pennello }
        } catch { }
    }

    # After a change of size the strip is read again once the size has stopped
    # changing: a resize is a burst of SizeChanged, and three hit tests a pixel
    # would be what makes a drag lag behind the hand.
    $chrome | Add-Member -MemberType ScriptMethod -Name PaintStripSoon -Value {
        try {
            if ($null -eq $this.StripTimer) {
                $t = New-Object System.Windows.Threading.DispatcherTimer
                $t.Interval = [TimeSpan]::FromMilliseconds(120)
                $io = $this
                $t.add_Tick({
                    param($src, $e)
                    try { $src.Stop(); $io.PaintStrip() } catch { }
                }.GetNewClosure())
                $this.StripTimer = $t
            }
            $this.StripTimer.Stop()
            $this.StripTimer.Start()
        } catch { }
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name SetBrandAction -Value {
        <#  The mark as a way back to wherever the application starts; see
            Set-SlantBrandAction. Nothing puts the plain mark back.  #>
        param($Action, [string]$Hint = '')
        Set-SlantBrandAction -Chrome $this -Action $Action -Hint $Hint
    }

    # ── the parts that read or write the window ─────────────────────────
    $chrome | Add-Member -MemberType ScriptMethod -Name Attach -Value {
        if ($this.Handle -ne [IntPtr]::Zero) { return }
        $handle = Get-SlantWindowHandle $this.Window
        if ($handle -eq [IntPtr]::Zero) { return }
        $this.Handle = $handle
        Set-SlantWindowFrame -Handle $handle -Border $this.Border -Corner $this.Corner `
            -Resizable $this.Resizable
        Set-SlantWindowScheme -Handle $handle -Palette $this.Palette
        [void]$this.PaintClear()
        [SlantUI.Chrome]::SetMaximized($handle, ($this.Maximized -or $this.Window.WindowState -eq 'Maximized'))
        $me = $this
        [SlantUI.Chrome]::OnSysCommand($handle, [Func[IntPtr, int, bool]] {
            param([IntPtr]$hwnd, [int]$command)
            $taken = $false
            try { $taken = [bool]$me.SystemCommand($command) } catch { $taken = $false }
            return $taken
        }.GetNewClosure())
        # A drag of an edge is a modal loop of Windows, and every pixel is a
        # WM_SIZE. An application that knows where that loop starts and where it
        # ends can freeze whatever would otherwise rewrap under the fingers, and
        # lay it out once at the end.
        [SlantUI.Chrome]::OnSizing($handle, [Action[IntPtr, bool]] {
            param([IntPtr]$hwnd, [bool]$active)
            if ($null -ne $me.OnSizing) { try { & $me.OnSizing $active } catch { } }
        }.GetNewClosure())
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name PaintClear -Value {
        <#  The colour the render thread clears the window to, made the
            window's own: what a maximise uncovers before the page has been
            laid out at the new size is then the page's colour and not black.
            See Set-SlantWindowClear.  #>
        if ($this.Handle -eq [IntPtr]::Zero) { return $false }
        try { return [bool](Set-SlantWindowClear -Window $this.Window -Palette $this.Palette) }
        catch { return $false }
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Shape -Value {
        <#  The band, cut to the real width of the name.  #>
        $width = $this.Element.ActualWidth
        if ($width -le 0) { return }
        $this.Band.Data = Get-SlantBandGeometry -Width $width `
            -BrandWidth ([Math]::Round($this.Brand.ActualWidth))
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name SetName -Value {
        param([string]$Bold, [string]$Name)
        $this.Name.Inlines.Clear()
        if ("$Bold" -ne '') {
            $strong = New-Object System.Windows.Documents.Run "$Bold"
            $strong.FontWeight = [System.Windows.FontWeight]::FromOpenTypeWeight(
                [int](Get-SlantMetric 'w-strong'))
            $strong.Foreground = $this.Brushes[(Get-SlantBandRole 'strong')]
            [void]$this.Name.Inlines.Add($strong)
        }
        if ("$Name" -ne '') { [void]$this.Name.Inlines.Add((New-Object System.Windows.Documents.Run "$Name")) }
        $this.Shape()
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name SetStatus -Value {
        <#  One line of the application's own text, in the thin half next to
            the window buttons. Empty takes the space back.  #>
        param([string]$Text)
        if ($null -eq $this.Status) {
            $line = New-Object System.Windows.Controls.TextBlock
            $line.FontFamily = New-Object System.Windows.Media.FontFamily (Get-SlantTokens).Fonts['font']
            $line.FontSize = [double](Get-SlantMetric 'fs-sm')
            $line.Foreground = $this.Brushes['text-3']
            $line.VerticalAlignment = 'Center'
            $line.TextWrapping = 'NoWrap'
            [void]$this.Extras.Children.Add($line)
            $this.Status = $line
        }
        $this.Status.Text = "$Text"
        if ("$Text" -eq '') { $this.Status.Visibility = 'Collapsed' }
        else { $this.Status.Visibility = 'Visible' }
    }

    # ── maximised, which is a state and never a zoom ─────────────────────
    $chrome | Add-Member -MemberType ScriptMethod -Name IsMaximized -Value {
        $this.Maximized -or ($this.Window.WindowState -eq 'Maximized')
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Remember -Value {
        <#  The size the window goes back to. Read off the window while it is
            a normal window, so a size the person chose is the one restored.  #>
        $w = $this.Window
        if ([double]::IsNaN($w.Left) -or [double]::IsNaN($w.Top)) { return }
        if ($w.ActualWidth -le 0 -or $w.ActualHeight -le 0) { return }
        $this.NormalRect = New-Object System.Windows.Rect $w.Left, $w.Top, $w.ActualWidth, $w.ActualHeight
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Track -Value {
        <#  Busy is the one that matters and the one that is easy to leave
            out. A window's Left and Width raise their events as they are
            written, so the move onto the work area arrives here while the
            maximised flag is still down, and the size the window should go
            back to is overwritten with the work area. The flag covers the
            whole of a state change, animated or not.  #>
        if ($this.Busy -or $this.Maximized -or $null -ne $this.Anim) { return }
        if ($this.Window.WindowState -ne 'Normal') { return }
        $this.Remember()
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name NormalBounds -Value {
        <#  Where a restore would put the window, whatever state it is in. A
            maximised window keeps it in RestoreBounds, which Windows fills.  #>
        $w = $this.Window
        if ($w.WindowState -ne 'Normal') {
            $rb = $w.RestoreBounds
            if (-not $rb.IsEmpty -and $rb.Width -ge 80 -and $rb.Height -ge 60) { return $rb }
        }
        $r = $this.NormalRect
        if ($r.Width -ge 80 -and $r.Height -ge 60) { return $r }
        $work = Get-SlantWorkArea $this.Window
        $wide = [Math]::Max(480, $work.Width * 0.7)
        $tall = [Math]::Max(320, $work.Height * 0.7)
        return (New-Object System.Windows.Rect ($work.X + ($work.Width - $wide) / 2),
            ($work.Y + ($work.Height - $tall) / 2), $wide, $tall)
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name SetMaximized -Value {
        param([bool]$On)
        $this.Maximized = $On
        if ($this.Handle -ne [IntPtr]::Zero) { [SlantUI.Chrome]::SetMaximized($this.Handle, $On) }
        $button = $this.Buttons['max']
        if ($null -ne $button) {
            if ($On) { $button.ToolTip = 'Restore' } else { $button.ToolTip = 'Maximise' }
            if ($button.Content -is [System.Windows.Shapes.Path]) {
                $glyph = $script:SlantGlyphs.Maximise
                if ($On) { $glyph = $script:SlantGlyphs.Restore }
                $button.Content.Data = [System.Windows.Media.Geometry]::Parse($glyph)
            }
        }
        $this.Shape()
        if ($null -ne $this.OnMaximized) { try { & $this.OnMaximized $On } catch { } }
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name StopAnim -Value {
        <#  Take the frame handler off. It is a static event, so a handler
            left on it goes on being raised for the life of the process, on
            every frame, for a window that has finished moving.  #>
        $run = $this.Anim
        $this.Anim = $null
        if ($null -eq $run) { return }
        try { [System.Windows.Media.CompositionTarget]::remove_Rendering($run.Handler) } catch { }
        $this.Busy = $false
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Place -Value {
        <#  The window put exactly there, in one call.

            Writing Left, Top, Width and Height is four calls into Windows
            and four layout passes. During a move that is a frame's whole
            budget spent four times over, and it is what a maximise looked
            like on a window with a document in it. One SetWindowPos is one
            pass, and WPF reads its own properties back out of the message.

            Windows counts in real pixels and WPF in its own, so the
            rectangle goes through the window's device transform, the same
            way Get-SlantWorkArea brings one back the other way. Without a
            handle there is nothing to call, and the properties are written
            instead.  #>
        param($To)
        $w = $this.Window
        $m = $this.Device
        if ($this.Handle -eq [IntPtr]::Zero -or $null -eq $m) {
            $w.Left = $To.X; $w.Top = $To.Y; $w.Width = $To.Width; $w.Height = $To.Height
            return
        }
        $a = $m.Transform((New-Object System.Windows.Point $To.X, $To.Y))
        $z = $m.Transform((New-Object System.Windows.Point ($To.X + $To.Width), ($To.Y + $To.Height)))
        [SlantUI.Chrome]::Place($this.Handle,
            [int][Math]::Round($a.X), [int][Math]::Round($a.Y),
            [int][Math]::Round($z.X - $a.X), [int][Math]::Round($z.Y - $a.Y))
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Sizing -Value {
        <#  The size is about to keep changing, or it has stopped. Raised by
            the window procedure around a drag of an edge, and by the library
            around a state change it animates: to an application the two are
            the same thing, and there is one thing to do about both.  #>
        param([bool]$Active)
        if ($this.Handle -ne [IntPtr]::Zero) {
            [SlantUI.Chrome]::RaiseSizing($this.Handle, $Active)
            return
        }
        if ($null -ne $this.OnSizing) { try { & $this.OnSizing $Active } catch { } }
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Animate -Value {
        <#  Move the window from where it is to a rectangle, over StateMs,
            with an ease out.

            The clock is the compositor's, not a timer's. A DispatcherTimer
            asked for sixteen milliseconds is handed twenty to forty, because
            it queues behind layout and input at the same priority, and the
            jitter is the whole of what a stutter is. Rendering is raised
            once per composed frame, right before the frame goes out, so a
            rectangle written in it lands in that frame and in no other.

            One placement a frame, through SetWindowPos, for the reason
            written above Place.

            And a window that cannot keep up does not stutter, it snaps.
            Measured on 2026-09-20, on a window with a hundred and twenty
            paragraphs of wrapping text in it: one step of a resize costs
            78 ms, because WPF lays the whole tree out inside the size
            message. Two hundred and forty milliseconds of hand animation
            over that is three visible steps, which reads worse than no
            animation at all. So the first frames are measured, and if they
            come in slower than SlowMs the rest of the move is done at once.
            The animation is for windows that can afford it.

            A throw inside a handler on a static event is worse than one in a
            timer, so every frame is inside a catch and the handler takes
            itself off.  #>
        param($To, $Done)
        $w = $this.Window
        if ($null -ne $this.Anim) { $this.StopAnim() }
        $from = New-Object System.Windows.Rect $w.Left, $w.Top, $w.ActualWidth, $w.ActualHeight
        $jump = ($this.StateMs -le 0 -or [double]::IsNaN($from.X) -or $from.Width -le 0)
        if ($jump) {
            $this.Busy = $true
            try { $this.Place($To) } finally { $this.Busy = $false }
            if ($null -ne $Done) { & $Done }
            return
        }

        # the scale factor is read once and not on every frame
        $this.Device = $null
        if ($this.Handle -ne [IntPtr]::Zero) {
            $src = [System.Windows.Interop.HwndSource]::FromHwnd($this.Handle)
            if ($null -ne $src -and $null -ne $src.CompositionTarget) {
                $this.Device = $src.CompositionTarget.TransformToDevice
            }
        }

        $run = [PSCustomObject]@{
            Start = [DateTime]::UtcNow; From = $from; To = $To; Ms = [double]$this.StateMs
            Done = $Done; Owner = $this; Handler = $null
            Last = [DateTime]::UtcNow; Frames = 0; Slow = 0
        }
        $this.Busy = $true
        # the application is told before the geometry starts moving: that way
        # whatever would rewrap is already frozen on the first frame
        $this.Sizing($true)
        $handler = [System.EventHandler] {
            param($sender, $e)
            $step = $run
            try {
                $ora = [DateTime]::UtcNow
                $part = ($ora - $step.Start).TotalMilliseconds / $step.Ms
                if ($part -gt 1) { $part = 1 }
                # what the frame before cost. Two slow ones running and the
                # animation stops: better one jump than three jerks
                $step.Frames++
                if ($step.Frames -gt 1) {
                    $costo = ($ora - $step.Last).TotalMilliseconds
                    if ($costo -gt $step.Owner.SlowMs) { $step.Slow++ } else { $step.Slow = 0 }
                    if ($step.Slow -ge 2) { $part = 1 }
                }
                $step.Last = $ora
                $ease = 1 - [Math]::Pow(1 - $part, 3)
                $r = New-Object System.Windows.Rect `
                    ($step.From.X + ($step.To.X - $step.From.X) * $ease),
                    ($step.From.Y + ($step.To.Y - $step.From.Y) * $ease),
                    ($step.From.Width + ($step.To.Width - $step.From.Width) * $ease),
                    ($step.From.Height + ($step.To.Height - $step.From.Height) * $ease)
                $step.Owner.Place($r)
                if ($part -ge 1) {
                    $owner = $step.Owner
                    $owner.StopAnim()
                    # the last word to WPF's own properties: the conversion
                    # into pixels rounds, and the size that is kept has to be
                    # exact
                    $owner.Busy = $true
                    try {
                        $win = $owner.Window
                        $win.Left = $step.To.X; $win.Top = $step.To.Y
                        $win.Width = $step.To.Width; $win.Height = $step.To.Height
                    } finally { $owner.Busy = $false }
                    $owner.Sizing($false)
                    if ($null -ne $step.Done) { & $step.Done }
                }
            } catch {
                try { $step.Owner.StopAnim() } catch { }
                try { $step.Owner.Sizing($false) } catch { }
            }
        }.GetNewClosure()
        $run.Handler = $handler
        $this.Anim = $run
        [System.Windows.Media.CompositionTarget]::add_Rendering($handler)
    }

    # Maximise and restore are the system's: a real WindowState, animated by
    # the compositor from a picture of the window, so nothing the page has
    # not drawn yet is ever in sight. Animate stays for an application that
    # wants to move the window somewhere by hand.
    $chrome | Add-Member -MemberType ScriptMethod -Name Maximize -Value {
        if ($this.Window.WindowState -ne 'Normal') { return }
        if ($null -ne $this.Anim) { $this.StopAnim() }
        $this.Remember()
        $this.Window.WindowState = 'Maximized'
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Restore -Value {
        if ($this.Window.WindowState -ne 'Maximized') { return }
        $this.Window.WindowState = 'Normal'
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name ToggleMaximize -Value {
        $on = ($this.Window.WindowState -eq 'Maximized')
        if ($null -eq $this.Buttons['max'] -and -not $on) { return }
        if ($on) { $this.Restore() } else { $this.Maximize() }
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Minimize -Value {
        $this.Window.WindowState = 'Minimized'
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.Window.Close() }

    $chrome | Add-Member -MemberType ScriptMethod -Name RestoreUnderCursor -Value {
        <#  Back to the normal size at once, with the cursor left at the same
            fraction of the width, so the band stays under the hand. It is
            what Windows does with a real maximised window.  #>
        param([double]$Fraction)
        $w = $this.Window
        $target = $this.NormalBounds()
        $cursor = $w.Left + $w.ActualWidth * $Fraction
        $this.SetMaximized($false)
        $this.Busy = $true
        try {
            $w.Left = $cursor - $target.Width * $Fraction
            $w.Width = $target.Width
            $w.Height = $target.Height
        } finally { $this.Busy = $false }
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name AbsorbZoom -Value {
        <#  Kept for the applications that called it: a zoom is no longer
            undone, it is what maximised is.  #>
        $this.SetMaximized($this.Window.WindowState -eq 'Maximized')
    }

    $chrome | Add-Member -MemberType ScriptMethod -Name SystemCommand -Value {
        <#  Win+Up, Win+Down and the taskbar menu: Windows acts on them
            itself now, with its own animation. The one thing taken here is a
            maximise on a window that has no maximise button.  #>
        param([int]$Command)
        if ($Command -eq 0xF030 -and $null -eq $this.Buttons['max']) { return $true }
        return $false
    }

    $chrome.Attach()
    $Window.add_SourceInitialized({ $chrome.Attach() }.GetNewClosure())
    $Window.add_Loaded({ $chrome.Attach(); [void]$chrome.PaintClear(); $chrome.Shape() }.GetNewClosure())
    # An application that changes the window's background (a theme, a page of
    # another colour) gets the clear colour changed with it. A descriptor's
    # handler is held by a static table, so it comes off when the window closes.
    try {
        $descriptor = [System.ComponentModel.DependencyPropertyDescriptor]::FromProperty(
            [System.Windows.Controls.Control]::BackgroundProperty, [System.Windows.Window])
        $onBackground = [System.EventHandler] { try { [void]$chrome.PaintClear() } catch { } }.GetNewClosure()
        $descriptor.AddValueChanged($Window, $onBackground)
        $chrome.ClearWatch = [PSCustomObject]@{ Descriptor = $descriptor; Handler = $onBackground }
    } catch { }
    $Window.add_ContentRendered({ $chrome.Shape(); $chrome.PaintStrip() }.GetNewClosure())
    $shell.add_SizeChanged({ $chrome.PaintStripSoon() }.GetNewClosure())
    $bar.Element.add_SizeChanged({ $chrome.Shape() }.GetNewClosure())
    $bar.Brand.add_SizeChanged({ $chrome.Shape() }.GetNewClosure())
    $Window.add_LocationChanged({ $chrome.Track() }.GetNewClosure())
    $Window.add_SizeChanged({ $chrome.Track() }.GetNewClosure())
    $Window.add_StateChanged({
        $st = $chrome.Window.WindowState
        if ($st -eq 'Minimized') { return }
        $chrome.SetMaximized($st -eq 'Maximized')
    }.GetNewClosure())
    $Window.add_Closed({
        if ($chrome.Handle -ne [IntPtr]::Zero) { [SlantUI.Chrome]::Forget($chrome.Handle) }
        $watch = $chrome.ClearWatch
        if ($null -ne $watch) {
            try { $watch.Descriptor.RemoveValueChanged($chrome.Window, $watch.Handler) } catch { }
            $chrome.ClearWatch = $null
        }
    }.GetNewClosure())

    # Anywhere on the band except the buttons drags the window, and two
    # clicks maximise it. A drag on a maximised window restores it first.
    $bar.Element.add_MouseLeftButtonDown({
        param($source, $click)
        try {
            if ($click.ClickCount -eq 2) {
                $chrome.ToggleMaximize()
                $click.Handled = $true
                return
            }
            if ($null -ne $chrome.Anim) { return }
            # From a maximised window the system's own drag: it restores under
            # the cursor and snaps, as every window does. DragMove only moves a
            # normal window.
            if ($chrome.Window.WindowState -eq 'Maximized' -and $chrome.Handle -ne [IntPtr]::Zero) {
                [SlantUI.Chrome]::DragByCaption($chrome.Handle)
            } else {
                $chrome.Window.DragMove()
            }
        } catch { }
    }.GetNewClosure())

    if ($null -ne $bar.Buttons['min']) {
        $bar.Buttons['min'].add_Click({ $chrome.Minimize() }.GetNewClosure())
    }
    if ($null -ne $bar.Buttons['max']) {
        $bar.Buttons['max'].add_Click({ $chrome.ToggleMaximize() }.GetNewClosure())
    }
    $bar.Buttons['close'].add_Click({ $chrome.Close() }.GetNewClosure())

    return $chrome
}

# ── the widgets that belong to the design, not to one application ──────────
# An application that wears this look should not have to draw its own dropdown
# and its own hover: those are the design, the same way the band and the
# palette are, and two applications that drew them separately would drift
# apart within a month. They live here, they are exported, and an application
# calls them.
#
# The colours come from the roles, not from names an application invented, so
# a palette change reaches them without anyone touching a widget.

function Get-SlantWidgetColours {
    <#  .SYNOPSIS  The handful of roles the widgets in this file draw with. #>
    $c = (Get-SlantPalette).Values
    $w = (Get-SlantPalette).Wpf
    return @{
        Panel3    = $c['surface-3']
        Control   = $c['control']
        Line      = $c['control-active']
        Hover     = $c['control-hover']
        TextSoft  = $c['text-2']
        TextDim   = $c['text-3']
        TextFaint = $c['text-4']
        Accent    = $c['accent']
        Overlay   = $w['overlay']      # it has an alpha: the Wpf form, not the CSS one
    }
}

# The log belongs to the application and not to the library: if it has one it
# says so, and from that moment the widgets write into it too.
$script:SlantLogger = $null

function Set-SlantLogger {
    <#  .SYNOPSIS  Give the library somewhere to write when a widget has
        something to report. Without one, it keeps quiet.  #>
    param([scriptblock]$Write)
    $script:SlantLogger = $Write
}

function Write-SlantNote([string]$riga) {
    $l = $script:SlantLogger
    if ($l) { try { & $l "slantui: $riga" } catch { } }
}

# --- the one hover --------------------------------------------------------------
# Under the pointer the background lightens a little: a ColorAnimation of 120 ms
# going in and 180 coming out, QuadraticEase, on the colour of the background and
# on nothing else. No border appearing, no change of size. It holds for
# everything: the Borders built by hand and the templated buttons, where the
# first Border of the template is the one animated. The animation sits ON TOP of
# the property and does not replace it: coming out it stops (FillBehavior Stop)
# and the background goes back to what setters and triggers say at that moment
# (the yellow of a tab that was chosen while the pointer was over it, the grey of
# a button that is off). Before this every template had its own IsMouseOver
# trigger, switching at once, and the Borders built by hand had nothing.
function Get-SlantHoverColor([System.Windows.Media.Color]$c, [double]$quanto) {
    # on a transparent background it lays down a pale veil
    if ($c.A -eq 0) { return [System.Windows.Media.Color]::FromArgb(0x1C, 0xFF, 0xFF, 0xFF) }
    $r = [byte][math]::Min(255, $c.R + (255 - $c.R) * $quanto)
    $g = [byte][math]::Min(255, $c.G + (255 - $c.G) * $quanto)
    $b = [byte][math]::Min(255, $c.B + (255 - $c.B) * $quanto)
    return [System.Windows.Media.Color]::FromArgb($c.A, $r, $g, $b)
}

# The Border to animate: the element itself, or the first Border in the template
# of a button (which has to be applied, if it has not been yet).
function Find-SlantHoverTarget($el) {
    if ($el -is [System.Windows.Controls.Border]) { return $el }
    if ($el -is [System.Windows.Controls.Control]) { try { [void]$el.ApplyTemplate() } catch { } }
    $coda = New-Object System.Collections.Generic.Queue[object]
    $coda.Enqueue($el)
    $n = 0
    while ($coda.Count -gt 0 -and $n -lt 80) {
        $x = $coda.Dequeue()
        $n++
        if (-not [object]::ReferenceEquals($x, $el) -and $x -is [System.Windows.Controls.Border]) { return $x }
        $k = 0
        try { $k = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($x) } catch { $k = 0 }
        for ($i = 0; $i -lt $k; $i++) { $coda.Enqueue([System.Windows.Media.VisualTreeHelper]::GetChild($x, $i)) }
    }
    return $null
}

function New-SlantHoverStoryboard($target, [System.Windows.Media.Color]$to, [int]$ms, [string]$fill, $from = $null) {
    $a = New-Object System.Windows.Media.Animation.ColorAnimation
    if ($null -ne $from) { $a.From = [System.Windows.Media.Color]$from }
    $a.To = $to
    $a.Duration = [TimeSpan]::FromMilliseconds($ms)
    $a.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
    $a.FillBehavior = $fill
    [System.Windows.Media.Animation.Storyboard]::SetTarget($a, $target)
    [System.Windows.Media.Animation.Storyboard]::SetTargetProperty($a, (New-Object System.Windows.PropertyPath("(0).(1)",
        @([System.Windows.Controls.Border]::BackgroundProperty, [System.Windows.Media.SolidColorBrush]::ColorProperty))))
    $sb = New-Object System.Windows.Media.Animation.Storyboard
    [void]$sb.Children.Add($a)
    return $sb
}

# The BASE colour of a brush: not the one that is seen, which during a hover or
# a transition is animated. A brush that is not frozen is animated in place (the
# Border holds the same object), so .Color would give the animated value and a
# comparison "the same colour?" would fail every time under the pointer.
function Get-SlantBaseBrushColor($brush) {
    try { return [System.Windows.Media.Color]$brush.GetAnimationBaseValue([System.Windows.Media.SolidColorBrush]::ColorProperty) }
    catch { return $brush.Color }
}

# Change a Border's background with a colour transition (140 ms) instead of
# switching at once: the base becomes the new colour straight away, and the
# animation runs from the old to the new and then stops, so the hover always
# reads the right base.
function Set-SlantBorderColor($border, [string]$hex, [bool]$animato = $true) {
    $bc = New-Object System.Windows.Media.BrushConverter
    $nuovo = $bc.ConvertFromString($hex)
    $vecchio = $null
    try {
        $bb = $border.GetAnimationBaseValue([System.Windows.Controls.Border]::BackgroundProperty)
        if ($bb -is [System.Windows.Media.SolidColorBrush]) { $vecchio = Get-SlantBaseBrushColor $bb }
    } catch { }
    # the same colour: nothing is touched. Assigning an equal brush would
    # detach the hover animation that is running (it lives on the brush), and the
    # button under the pointer would go back to unlit on every redraw
    if ($null -ne $vecchio -and $vecchio -eq $nuovo.Color) { return }
    $border.Background = $nuovo
    if ($animato -and $null -ne $vecchio) {
        try { (New-SlantHoverStoryboard $border $nuovo.Color 140 'Stop' $vecchio).Begin($border, $true) } catch { }
    }
}

function Add-SlantHover {
    param($Element, $Target = $null, [double]$Amount = 0.10)
    if (-not $Element) { return }
    # what lights up under the pointer is what gets clicked, so the hand belongs
    # here too: a button that does not show it reads as a label
    try { if (-not $Element.Cursor) { $Element.Cursor = 'Hand' } } catch { }
    $stato = [PSCustomObject]@{ Target = $Target; Quanto = $Amount }
    $Element.add_MouseEnter({
        param($src, $e)
        try {
            $t = $stato.Target
            if (-not $t) { $t = Find-SlantHoverTarget $src; if (-not $t) { $global:SlantHoverLast = "enter: no Border under $($src.GetType().Name)"; return }; $stato.Target = $t }
            $bb = $t.GetAnimationBaseValue([System.Windows.Controls.Border]::BackgroundProperty)
            if ($bb -isnot [System.Windows.Media.SolidColorBrush]) { $global:SlantHoverLast = "enter: background is not a SolidColorBrush on $($src.GetType().Name)"; return }
            $a = Get-SlantHoverColor (Get-SlantBaseBrushColor $bb) $stato.Quanto
            $sb = New-SlantHoverStoryboard $t $a 120 'HoldEnd'
            $sb.Begin($t, $true)
            # a trace for the smoke test and for the log: the last hover started
            $global:SlantHoverLast = "enter: $($src.GetType().Name) $($bb.Color) -> $a"
        } catch { $global:SlantHoverLast = "enter: error $($_.Exception.Message)" }
    }.GetNewClosure())
    $Element.add_MouseLeave({
        param($src, $e)
        try {
            $t = $stato.Target
            if (-not $t) { return }
            $bb = $t.GetAnimationBaseValue([System.Windows.Controls.Border]::BackgroundProperty)
            if ($bb -isnot [System.Windows.Media.SolidColorBrush]) { return }
            $sb = New-SlantHoverStoryboard $t (Get-SlantBaseBrushColor $bb) 180 'Stop'
            $sb.Begin($t, $true)
        } catch { }
    }.GetNewClosure())
}


# Is one element inside another? The visual tree is walked up from the real
# source of the click (which is always the leaf: a TextBlock, a Path) until it is
# found. The dropdown needs it to know whether a press landed on its own button,
# inside itself, or outside both; and it is the visual tree that has to be walked
# and not the logical one, because the content of a Popup lives in a tree of its
# own that starts at the PopupRoot.
function Test-SlantVisualAncestor($nodo, $radice) {
    if ($null -eq $nodo -or $null -eq $radice) { return $false }
    try {
        $x = $nodo
        if ($x -is [System.Windows.FrameworkContentElement]) { $x = $x.Parent }
        $n = 0
        while ($null -ne $x -and $n -lt 200) {
            if ([object]::ReferenceEquals($x, $radice)) { return $true }
            $n++
            $su = $null
            if ($x -is [System.Windows.Media.Visual] -or $x -is [System.Windows.Media.Media3D.Visual3D]) {
                $su = [System.Windows.Media.VisualTreeHelper]::GetParent($x)
            }
            if ($null -eq $su -and $x -is [System.Windows.FrameworkElement]) { $su = $x.Parent }
            $x = $su
        }
    } catch { }
    return $false
}

# A drawing inside a circle: the flag of a language, the mark of an engine.
#
# Until November 2026 the picker put the application's own icon (a bordered
# box, 18 by 13.5) inside a Viewbox in UniformToFill, inside a grid clipped
# round. Centred, it was cut evenly, but three things were left. The box's one
# pixel border came along scaled by 1.037 and stayed inside the disc as a flat
# band at the top and another at the bottom: the coloured area measured 14 by
# 12, and the flag read as a pill lying on its side. The border is
# snapped to device pixels, so at 1x and 2x the two bands came out of
# different heights and moved the flag by a fifth of a pixel. And a mark that
# is not a rectangle (the llama, the star) was filled into the circle too, and
# the circle cut its ears off.
#
# Here nothing is placed and then cut. The circle IS the drawing: an ellipse
# whose fill is the image, through a brush that centres it (AlignmentX and
# AlignmentY) and either covers the disc (a flag, cropped evenly on the long
# side) or sits inside it whole (a mark, on its coin). The ellipse has a size
# that is an even number of pixels less than the coin, so its offset is a
# whole number at every scale and there is nothing for layout rounding to move.
#
# Nor is there anything for it to resize, because the disc does no layout
# rounding at all. The frame of a dropdown rounds its layout, and that is
# inherited: at 125 per cent the 18 of a row's coin is 22.5 device pixels, the
# rounding made it 22, and the coin came out 17.6 wide with its centre a fifth
# of a pixel up and to the left of where a coin of 18 has it; at 175 per cent
# 18.29 and the other way. The flag stayed concentric with the coin, but the
# circle was not the size the row asked for, and the row's disc no longer
# matched the pill's, which is not rounded.
function New-SlantDisc {
    param(
        [Parameter(Mandatory = $true)]$Source,
        [double]$Size = 22,
        [double]$Inner = 14,
        [ValidateSet('Cover', 'Contain')][string]$Fit = 'Cover',
        [string]$Coin = '#2A2A31'
    )
    $bc = New-Object System.Windows.Media.BrushConverter
    $g = New-Object System.Windows.Controls.Grid
    $g.Width = $Size; $g.Height = $Size
    $g.VerticalAlignment = 'Center'
    $g.HorizontalAlignment = 'Center'
    $g.SnapsToDevicePixels = $false
    # the coin and the drawing inherit it from here
    $g.UseLayoutRounding = $false
    if ($Coin) {
        $moneta = New-Object System.Windows.Shapes.Ellipse
        $moneta.Width = $Size; $moneta.Height = $Size
        $moneta.Fill = $bc.ConvertFromString($Coin)
        [void]$g.Children.Add($moneta)
    }
    $pennello = New-Object System.Windows.Media.ImageBrush
    $pennello.ImageSource = $Source
    $pennello.AlignmentX = 'Center'
    $pennello.AlignmentY = 'Center'
    $pennello.Stretch = $(if ($Fit -eq 'Cover') { 'UniformToFill' } else { 'Uniform' })
    if ($pennello.CanFreeze) { $pennello.Freeze() }
    if ($Fit -eq 'Cover') {
        $disco = New-Object System.Windows.Shapes.Ellipse
    } else {
        # a mark is not cut: it is a square the size of the inner circle's
        # bounding box, and the mark sits whole inside it, centred on its own
        # bounds (which for a drawing are its shapes, not its canvas)
        $disco = New-Object System.Windows.Shapes.Rectangle
    }
    $disco.Width = $Inner; $disco.Height = $Inner
    # the frame of a dropdown snaps to device pixels and its children inherit
    # it: a rectangle snapped there lands a third of a pixel up and to the left
    # at 3x, and a mark is the one thing in here that has to be centred
    $disco.SnapsToDevicePixels = $false
    $disco.UseLayoutRounding = $false
    $disco.HorizontalAlignment = 'Center'
    $disco.VerticalAlignment = 'Center'
    $disco.Fill = $pennello
    [void]$g.Children.Add($disco)
    # what the tests and the applications look for
    $g.Tag = "slant-disc:$Fit"
    return $g
}

# The image an entry offers for its disc: a source, or a scriptblock that
# returns one. Nothing, when it offers none or its scriptblock fails.
function Get-SlantDiscSource($voce) {
    try {
        $d = $voce.Disc
        if ($null -eq $d) { return $null }
        if ($d -is [scriptblock]) { $d = & $d }
        if ($d -is [System.Windows.Media.ImageSource]) { return $d }
    } catch { }
    return $null
}

function New-SlantPicker {
    param(
        [array]$Items,
        [string]$Current = "",
        [double]$TagWidth = 0,
        [scriptblock]$OnChange = $null,
        [scriptblock]$OnOpen = $null,
        # How tall the dropdown is allowed to get. With six entries it is not
        # needed; with forty it is: a list as tall as the window is a wall, and
        # the last rows are under the edge anyway. Shorter, and scrolling, reads
        # better, and the row that is current brings itself into view when it
        # opens.
        [double]$MaxHeight = 0,
        # The button as a pill with a circle: 30 high, the radius half the
        # height, the icon inside a 22 circle concentric with the left cap and 4
        # px of border all round, then the tag, an optional second word in the
        # faint text, and a chevron. Without it, the button of before: a small
        # rounded rectangle, which the applications already using this keep.
        [switch]$Pill,
        # Something to put under the list, rebuilt on every opening: a section
        # of its own (the models and the levels of reasoning of an engine, for
        # instance), which is not an entry and does not close the dropdown by
        # itself. The scriptblock returns a UIElement, or nothing.
        [scriptblock]$Footer = $null,
        # The pill without the circle: the same 30-high pill with a radius of
        # half its height, the tag and the chevron, for a dropdown whose
        # entries are words and nothing else (a sort order, a model, a voice).
        # Without it an application with only words to offer fell back on the
        # system ComboBox, which is light, square and opens its own way.
        [switch]$Plain,
        # The button's width and height, when the row it sits in wants them
        # fixed: a caption longer than the width is cut with an ellipsis, and
        # the chevron keeps its place at the right end. Zero means the
        # natural measure (30 high for -Pill and -Plain, 26 otherwise).
        [double]$Width = 0,
        [double]$Height = 0,
        # An element of the application's own that opens the dropdown in place
        # of the picker's button: a word on a page that is not dark, which has
        # to keep the page's colours, and still opens the library's dropdown.
        # The anchor is not touched (not lit, not moved, no tooltip written);
        # the picker's Element holds only the popup and has to be put in the
        # tree somewhere near it, for the popup to find the window's resources.
        $Anchor = $null
    )
    $pal = Get-SlantWidgetColours
    $bc = New-Object System.Windows.Media.BrushConverter
    $font = New-Object System.Windows.Media.FontFamily("Segoe UI")

    $radice = New-Object System.Windows.Controls.Grid
    $radice.HorizontalAlignment = 'Left'

    $asola = ($Pill -or $Plain)
    $fondoBtn = $(if ($asola) { $pal.Control } else { $pal.Panel3 })
    $alto = $(if ($Height -gt 0) { $Height } elseif ($asola) { 30 } else { 26 })
    $btn = New-Object System.Windows.Controls.Border
    $btn.Background = $bc.ConvertFromString($fondoBtn)
    $btn.CornerRadius = New-Object System.Windows.CornerRadius($(if ($asola) { $alto / 2 } else { 5 }))
    $btn.Height = $alto
    $btn.Padding = $(if ($Pill) { New-Object System.Windows.Thickness(4, 0, 10, 0) }
                     elseif ($Plain) { New-Object System.Windows.Thickness(12, 0, 10, 0) }
                     else { New-Object System.Windows.Thickness(9, 0, 9, 0) })
    if ($Width -gt 0) { $btn.Width = $Width }
    $btn.Cursor = 'Hand'
    # A dock and not a stack: at its natural width it lays the same row out,
    # and when the application widens the button (SetMinWidth) the dot and the
    # chevron stay at the right end instead of trailing after the caption.
    $riga = New-Object System.Windows.Controls.DockPanel
    $riga.LastChildFill = $false
    $riga.VerticalAlignment = 'Center'
    $ospiteIcona = New-Object System.Windows.Controls.ContentControl
    $ospiteIcona.VerticalAlignment = 'Center'
    # in the pill the icon sits inside its circle, cut round: a flag is a
    # disc there, the logo of an engine a mark on a dark coin
    $cerchioIcona = $null
    if ($Pill) {
        $cerchioIcona = New-Object System.Windows.Controls.Border
        $cerchioIcona.Width = 22; $cerchioIcona.Height = 22
        $cerchioIcona.CornerRadius = New-Object System.Windows.CornerRadius(11)
        $cerchioIcona.Background = $bc.ConvertFromString('#2A2A31')
        $cerchioIcona.VerticalAlignment = 'Center'
        $tondo = New-Object System.Windows.Controls.Grid
        $tondo.Width = 14; $tondo.Height = 14
        $tondo.Clip = New-Object System.Windows.Media.EllipseGeometry((New-Object System.Windows.Point(7, 7)), 7, 7)
        $vbIcona = New-Object System.Windows.Controls.Viewbox
        $vbIcona.Stretch = 'UniformToFill'
        # Filling the circle makes a flag wider than it, and a box wider than
        # its slot is laid down from the left edge when its alignment is
        # Stretch: the flag was cut on the right only and sat off centre in the
        # disc. Centred, it is cut the same on both sides.
        $vbIcona.HorizontalAlignment = 'Center'
        $vbIcona.VerticalAlignment = 'Center'
        $vbIcona.Child = $ospiteIcona
        [void]$tondo.Children.Add($vbIcona)
        $cerchioIcona.Child = $tondo
    }
    $sigla = New-Object System.Windows.Controls.TextBlock
    $sigla.FontSize = $(if ($asola -and $alto -ge 28) { 12.5 } else { 11.5 })
    $sigla.FontFamily = $font
    $sigla.Foreground = $bc.ConvertFromString($pal.TextSoft)
    $sigla.VerticalAlignment = 'Center'
    $sigla.Margin = $(if ($Pill) { New-Object System.Windows.Thickness(9, 0, 0, 1) }
                      elseif ($Plain) { New-Object System.Windows.Thickness(0, 0, 0, 1) }
                      else { New-Object System.Windows.Thickness(7, 0, 0, 0) })
    if ($TagWidth -gt 0 -and -not $Pill) { $sigla.Width = $TagWidth }
    if ($TagWidth -gt 0 -and $Pill) { $sigla.MinWidth = $TagWidth }
    $seconda = New-Object System.Windows.Controls.TextBlock
    $seconda.FontSize = 12
    $seconda.FontFamily = $font
    $seconda.Foreground = $bc.ConvertFromString($pal.TextFaint)
    $seconda.VerticalAlignment = 'Center'
    $seconda.Margin = New-Object System.Windows.Thickness(6, 0, 0, 1)
    $seconda.Visibility = 'Collapsed'
    # the status dot, when an entry has one: it says whether the work stays on
    # this machine or leaves it, and it is the most important thing this dropdown
    # has to say
    $punto = New-Object System.Windows.Shapes.Ellipse
    $punto.Width = 6; $punto.Height = 6
    $punto.VerticalAlignment = 'Center'
    $punto.Margin = New-Object System.Windows.Thickness(7, 0, 0, 0)
    $punto.Visibility = 'Collapsed'
    $freccia = New-Object System.Windows.Shapes.Path
    if ($asola) {
        # the chevron of the pills, drawn as a stroke and not a filled wedge
        $freccia.Data = [System.Windows.Media.Geometry]::Parse("M 0,0 L 3.4,3.4 L 6.8,0")
        $freccia.Stroke = $bc.ConvertFromString($pal.TextFaint)
        $freccia.StrokeThickness = 1.4
        $freccia.StrokeStartLineCap = 'Round'
        $freccia.StrokeEndLineCap = 'Round'
        $freccia.StrokeLineJoin = 'Round'
        $freccia.Margin = New-Object System.Windows.Thickness(8, 1, 0, 0)
    } else {
        $freccia.Data = [System.Windows.Media.Geometry]::Parse("M 0,0 L 4.5,0 L 2.25,6.5 Z")
        $freccia.Fill = $bc.ConvertFromString($pal.TextDim)
        $freccia.Margin = New-Object System.Windows.Thickness(9, 1, 0, 0)
    }
    $freccia.VerticalAlignment = 'Center'
    if ($Pill) { [void]$riga.Children.Add($cerchioIcona) } elseif (-not $Plain) { [void]$riga.Children.Add($ospiteIcona) }
    [void]$riga.Children.Add($sigla)
    [void]$riga.Children.Add($seconda)
    # the chevron first, so that it takes the right end and the dot sits
    # just before it
    [System.Windows.Controls.DockPanel]::SetDock($freccia, 'Right')
    [System.Windows.Controls.DockPanel]::SetDock($punto, 'Right')
    [void]$riga.Children.Add($freccia)
    [void]$riga.Children.Add($punto)
    $btn.Child = $riga
    # a fixed width: the caption takes what is left once the padding and the
    # chevron are counted, is cut with an ellipsis past it, and the chevron
    # stays at the right end whatever the caption says
    if ($Width -gt 0) {
        $sigla.TextTrimming = 'CharacterEllipsis'
        $sigla.Width = [Math]::Max(10, $Width - $btn.Padding.Left - $btn.Padding.Right - $freccia.Margin.Left - 8 - $sigla.Margin.Left)
    }
    if ($Anchor) {
        # the application's own element is the button: it keeps its look
        $btn = $Anchor
    } else {
        [void]$radice.Children.Add($btn)
        Add-SlantHover $btn
    }

    # An open dropdown is a state, and it has to be seen once the pointer has
    # gone elsewhere: while it stays down the button's background sits on the
    # lighter colour, and goes back to its own when it closes again (on a second
    # click, on a choice, or on a click outside, which are all Closed on the
    # popup). The pointer goes on lightening it the way it lightens every other
    # button: it lightens from there, because Add-SlantHover starts at the base
    # value, and the base value is what this function rewrites.
    $fondoBase = ([System.Windows.Media.SolidColorBrush]$bc.ConvertFromString($fondoBtn)).Color
    $fondoAcceso = Get-SlantHoverColor $fondoBase 0.14
    $accendi = {
        param([bool]$giu)
        if ($Anchor) { return }
        try {
            $vecchio = $null
            $bb = $btn.GetAnimationBaseValue([System.Windows.Controls.Border]::BackgroundProperty)
            if ($bb -is [System.Windows.Media.SolidColorBrush]) { $vecchio = Get-SlantBaseBrushColor $bb }
            $target = $(if ($giu) { $fondoAcceso } else { $fondoBase })
            $btn.Background = New-Object System.Windows.Media.SolidColorBrush($target)
            if ($null -ne $vecchio -and $vecchio -ne $target) {
                $ms = $(if ($giu) { 120 } else { 180 })
                (New-SlantHoverStoryboard $btn $target $ms 'Stop' $vecchio).Begin($btn, $true)
            }
        } catch { }
    }.GetNewClosure()

    $pop = New-Object System.Windows.Controls.Primitives.Popup
    $pop.PlacementTarget = $btn
    $pop.Placement = 'Bottom'
    # StaysOpen is True, and that is what makes the click predictable. With
    # False it is the popup that takes the mouse: the press on the button goes to
    # IT, it closes on the MouseDown, and the release that follows finds the
    # dropdown already closed and opens it again. From outside this looked like a
    # dropdown that never closed on the second click, and the cure before this
    # one was to guess where the close had come from by looking at whether the
    # button was held down over the button: it worked almost every time, and
    # "almost" is not enough for a button. Now there is nothing to guess. The
    # dropdown has a state of its own ($stato.Giu), the button toggles it on the
    # press, and closing it for a click elsewhere is the job of a handler on the
    # window that can tell three cases apart: inside the button (the button
    # decides), inside the dropdown (a choice), outside both (it closes).
    $pop.StaysOpen = $true
    $pop.AllowsTransparency = $true
    # no system PopupAnimation: its fade starts from nothing and the content
    # lays itself out while it runs, which is exactly the flicker to be rid of.
    # The frame does the animation, on Opened, when the content already has its
    # size: it rises six pixels and opens from 96 per cent, which is the movement
    # a menu makes when it comes down.
    $pop.PopupAnimation = 'None'
    $pop.VerticalOffset = 4
    $cornice = New-Object System.Windows.Controls.Border
    $cornice.Background = $bc.ConvertFromString($pal.Overlay)
    $cornice.BorderThickness = New-Object System.Windows.Thickness(0)
    $cornice.CornerRadius = New-Object System.Windows.CornerRadius(6)
    $cornice.Padding = New-Object System.Windows.Thickness(4)
    $cornice.Margin = New-Object System.Windows.Thickness(10)   # room for the shadow
    $cornice.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0)
    $cornice.SnapsToDevicePixels = $true
    $cornice.UseLayoutRounding = $true
    $ombra = New-Object System.Windows.Media.Effects.DropShadowEffect
    $ombra.BlurRadius = 18; $ombra.ShadowDepth = 0; $ombra.Opacity = 0.55
    $ombra.Color = [System.Windows.Media.Colors]::Black
    $cornice.Effect = $ombra
    # the list scrolls instead of growing past the edge of the window
    $scorri = New-Object System.Windows.Controls.ScrollViewer
    $scorri.VerticalScrollBarVisibility = 'Auto'
    $scorri.HorizontalScrollBarVisibility = 'Disabled'
    $scorri.CanContentScroll = $false
    $scorri.Padding = New-Object System.Windows.Thickness(0)
    $lista = New-Object System.Windows.Controls.StackPanel
    $scorri.Content = $lista
    # the footer, when there is one, goes in as the last child of the list on
    # every opening: the list stays the scroll viewer's content, which is the
    # shape the applications (and the tests) already walk
    $piede = New-Object System.Windows.Controls.ContentControl
    $piede.Tag = '__footer__'
    $cornice.Child = $scorri
    $pop.Child = $cornice
    [void]$radice.Children.Add($pop)

    # The state in a shared object: inside a closure $script: is the module
    # scope of the closure and not the one of this file, and a write in there
    # goes nowhere. Giu is the logical state of the dropdown, and it does not
    # agree with Popup.IsOpen while the way out is animating.
    $stato = [PSCustomObject]@{ Code = "$Current"; Voci = @($Items); Riempita = $false
                                Giu = $false; Chiudendo = $false; Agganciato = $false
                                Chiudi = $null; Caption = ""; Sub = "" }

    # the way in and the way out. The transform group is built once and reused,
    # so transforms do not pile up on every opening
    $scalaPop = New-Object System.Windows.Media.ScaleTransform(1.0, 1.0)
    $slittaPop = New-Object System.Windows.Media.TranslateTransform(0.0, 0.0)
    $gruppoPop = New-Object System.Windows.Media.TransformGroup
    [void]$gruppoPop.Children.Add($scalaPop)
    [void]$gruppoPop.Children.Add($slittaPop)
    $cornice.RenderTransform = $gruppoPop
    # The way in: the fade comes first and is short (110 ms), the movement lasts
    # almost twice as long (210) and ends on a quintic, which starts quickly and
    # settles without stopping dead. The two lengths differ on purpose: with one
    # length the panel looks like it slides in already opaque, and the end of the
    # movement is seen as a break.
    $entra = {
        try {
            $morbida = New-Object System.Windows.Media.Animation.QuinticEase
            $morbida.EasingMode = 'EaseOut'
            $piana = New-Object System.Windows.Media.Animation.QuadraticEase
            $piana.EasingMode = 'EaseOut'
            $cornice.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
            $op = New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, [TimeSpan]::FromMilliseconds(110))
            $op.EasingFunction = $piana
            $cornice.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $op)
            $su = New-Object System.Windows.Media.Animation.DoubleAnimation(-7.0, 0.0, [TimeSpan]::FromMilliseconds(210))
            $su.EasingFunction = $morbida
            $slittaPop.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $su)
            foreach ($pr in @([System.Windows.Media.ScaleTransform]::ScaleXProperty,
                              [System.Windows.Media.ScaleTransform]::ScaleYProperty)) {
                $sc = New-Object System.Windows.Media.Animation.DoubleAnimation(0.965, 1.0, [TimeSpan]::FromMilliseconds(210))
                $sc.EasingFunction = $morbida
                $scalaPop.BeginAnimation($pr, $sc)
            }
        } catch { }
    }.GetNewClosure()
    $pop.add_Opened({ & $entra }.GetNewClosure())

    # The way out. A dropdown that vanishes at once reads as an error, and to
    # animate it the popup has to be held open while it goes: the real close
    # comes from a timer of 130 ms and not from the animation's Completed,
    # because a Completed that for whatever reason does not arrive would leave
    # the dropdown open for ever. The timer beats once and stops, and its body is
    # in a try/catch, which is the rule of this house: an exception inside a tick
    # stops that timer for ever.
    $chiusura = New-Object System.Windows.Threading.DispatcherTimer
    $chiusura.Interval = [TimeSpan]::FromMilliseconds(130)
    $chiusura.add_Tick({
        try {
            $chiusura.Stop()
            if ($stato.Chiudendo) {
                $stato.Chiudendo = $false
                $pop.IsOpen = $false
                $cornice.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
                $cornice.Opacity = 1.0
            }
        } catch { }
    }.GetNewClosure())

    $esce = {
        try {
            $dentro = New-Object System.Windows.Media.Animation.QuadraticEase
            $dentro.EasingMode = 'EaseIn'
            $op = New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, [TimeSpan]::FromMilliseconds(120))
            $op.EasingFunction = $dentro
            $cornice.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $op)
            $giu = New-Object System.Windows.Media.Animation.DoubleAnimation(-5.0, [TimeSpan]::FromMilliseconds(120))
            $giu.EasingFunction = $dentro
            $slittaPop.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $giu)
            foreach ($pr in @([System.Windows.Media.ScaleTransform]::ScaleXProperty,
                              [System.Windows.Media.ScaleTransform]::ScaleYProperty)) {
                $sc = New-Object System.Windows.Media.Animation.DoubleAnimation(0.985, [TimeSpan]::FromMilliseconds(120))
                $sc.EasingFunction = $dentro
                $scalaPop.BeginAnimation($pr, $sc)
            }
        } catch { }
        $chiusura.Stop()
        $chiusura.Start()
    }.GetNewClosure()

    $mostra = {
        param([string]$code)
        $voce = @($stato.Voci | Where-Object { $_.Code -eq $code }) | Select-Object -First 1
        if (-not $voce -and @($stato.Voci).Count -gt 0) { $voce = @($stato.Voci)[0] }
        if (-not $voce) { return }
        $stato.Code = "$($voce.Code)"
        # In the pill, an entry that offers its art as an image (Disc) is drawn
        # as the circle itself, centred to the pixel (New-SlantDisc). One that
        # offers only an element (Visual) goes in the box of before, scaled to
        # fill and cut round: a language added by hand has no flag, only its
        # letters, and those are not an image.
        $arte = $null
        if ($cerchioIcona) { $arte = Get-SlantDiscSource $voce }
        if ($arte) {
            $adatta = $(if ("$($voce.DiscFit)" -eq 'Contain') { 'Contain' } else { 'Cover' })
            $cerchioIcona.Child = New-SlantDisc -Source $arte -Size 22 -Coin '' -Fit $adatta `
                                                -Inner $(if ($adatta -eq 'Contain') { 12 } else { 14 })
            $ospiteIcona.Content = $null
        } else {
            if ($cerchioIcona -and -not [object]::ReferenceEquals($cerchioIcona.Child, $tondo)) { $cerchioIcona.Child = $tondo }
            $ospiteIcona.Content = $(if ($voce.Visual) { & $voce.Visual } else { $null })
        }
        # a caption set from outside (SetCaption) wins over the entry's tag: the
        # pill of an engine says its model, not its name
        $sigla.Text = $(if ($stato.Caption) { "$($stato.Caption)" } elseif ($voce.Tag) { "$($voce.Tag)" } else { $stato.Code.ToUpper() })
        $seconda.Text = "$($stato.Sub)"
        $seconda.Visibility = $(if ($stato.Sub) { 'Visible' } else { 'Collapsed' })
        if ($voce.Dot) {
            $punto.Fill = $bc.ConvertFromString("$($voce.Dot)")
            $punto.Visibility = 'Visible'
        } else { $punto.Visibility = 'Collapsed' }
        if ($voce.Tip -and -not $Anchor) { $btn.ToolTip = "$($voce.Tip)" }
    }.GetNewClosure()

    # The rows are built on the FIRST opening and not at startup. Drawing five
    # flags costs: the SVGs sit on a synced drive and the first read pulls them
    # down, and the Spanish coat of arms on its own is 542 paths. At the opening
    # of the window that would be eight tenths of a second of ice, against the
    # rule that nothing over a tenth of a second belongs on the drawing thread.
    $riempi = {
        if ($stato.Riempita) { return }
        $stato.Riempita = $true
        # These are for the closure of the single row, which is born inside
        # this one: in there only the LOCAL variables of this block are visible,
        # not the ones of the function. Without copying them, $pop, $mostra and
        # $OnChange arrived null, the click on an entry did nothing and the catch
        # below swallowed the error: the dropdown stayed open and the value
        # stayed where it was. It is the same trip the handlers further down
        # take, and it is written out again there.
        $ilPop = $pop
        $ilMostra = $mostra
        $ilCambia = $OnChange
        $ilAccendi = $accendi
        $loStato = $stato
        # Every row is a grid and not a stack, and the four columns have the
        # same width in every row: logo, tag, name and note all start at the
        # same x. Stacked, every row laid itself out on its own and each note
        # ended up at a different distance from the left, which is what the
        # dropdown looked like: the notes scattered down the right hand side.
        # The widths are measured once, here, when the rows are built, and
        # written down as fixed widths. They used to be shared at layout time
        # (SharedSizeGroup), which is the same picture but is paid again on
        # every opening, because a popup lays its content out from scratch each
        # time it opens: with forty-five rows that was most of the opening.
        $gruppi = @('pkIcon', 'pkTag', 'pkLabel', 'pkNote')
        $righe = New-Object System.Collections.ArrayList
        foreach ($l in @($stato.Voci)) {
            $codice = "$($l.Code)"
            $vr = New-Object System.Windows.Controls.Border
            $vr.Background = [System.Windows.Media.Brushes]::Transparent
            $vr.CornerRadius = New-Object System.Windows.CornerRadius(4)
            $vr.Padding = New-Object System.Windows.Thickness(8, 5, 12, 5)
            $vr.Cursor = 'Hand'
            $sp = New-Object System.Windows.Controls.Grid
            foreach ($g in $gruppi) {
                $cd = New-Object System.Windows.Controls.ColumnDefinition
                $cd.Width = New-Object System.Windows.GridLength(0, 'Auto')
                [void]$sp.ColumnDefinitions.Add($cd)
            }
            # the same disc as the pill, a size smaller: a flag in the list is
            # the flag on the button, not a rectangle that becomes a circle
            # once chosen
            $arteR = $null
            if ($Pill) { $arteR = Get-SlantDiscSource $l }
            if ($arteR) {
                $fitR = $(if ("$($l.DiscFit)" -eq 'Contain') { 'Contain' } else { 'Cover' })
                $vis = New-SlantDisc -Source $arteR -Size 18 -Fit $fitR -Inner $(if ($fitR -eq 'Contain') { 12 } else { 14 })
                [System.Windows.Controls.Grid]::SetColumn($vis, 0)
                [void]$sp.Children.Add($vis)
            } elseif ($l.Visual) {
                $vis = & $l.Visual
                if ($vis) {
                    [System.Windows.Controls.Grid]::SetColumn($vis, 0)
                    [void]$sp.Children.Add($vis)
                }
            }
            $tc = New-Object System.Windows.Controls.TextBlock
            $tc.Text = $(if ($l.Tag) { "$($l.Tag)" } else { $codice.ToUpper() })
            $tc.FontSize = 11.5
            $tc.FontFamily = $font
            $tc.MinWidth = $(if ($TagWidth -gt 0) { $TagWidth } else { 26 })
            $tc.Foreground = $bc.ConvertFromString($pal.TextSoft)
            $tc.VerticalAlignment = 'Center'
            $tc.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
            [System.Windows.Controls.Grid]::SetColumn($tc, 1)
            $tn = New-Object System.Windows.Controls.TextBlock
            $tn.Text = "$($l.Label)"
            $tn.FontSize = 11.5
            $tn.FontFamily = $font
            $tn.Foreground = $bc.ConvertFromString($pal.TextDim)
            $tn.VerticalAlignment = 'Center'
            $tn.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
            [System.Windows.Controls.Grid]::SetColumn($tn, 2)
            [void]$sp.Children.Add($tc)
            [void]$sp.Children.Add($tn)
            # the note on the right: where the work ends up, or that the entry
            # still needs setting up
            if ($l.Note) {
                $tz = New-Object System.Windows.Controls.TextBlock
                $tz.Text = "$($l.Note)"
                $tz.FontSize = 10.5
                $tz.FontFamily = $font
                $tz.Foreground = $bc.ConvertFromString($(if ($l.Dot) { "$($l.Dot)" } else { $pal.TextFaint }))
                $tz.VerticalAlignment = 'Center'
                $tz.HorizontalAlignment = 'Right'
                $tz.Margin = New-Object System.Windows.Thickness(18, 0, 0, 0)
                [System.Windows.Controls.Grid]::SetColumn($tz, 3)
                [void]$sp.Children.Add($tz)
            }
            $vr.Child = $sp
            # the entry's code on the row: the label does not say it (an entry
            # can read "English" and be called 'en'), and without this an
            # automated check cannot pick out one row in particular
            $vr.Tag = $codice
            # the current row carries the lit background: in a list of forty
            # entries, knowing where you are is worth more than anything else
            if ($codice -eq $loStato.Code) { $vr.Background = $bc.ConvertFromString($pal.Panel3) }
            if ($l.Tip) { $vr.ToolTip = "$($l.Tip)" }
            Add-SlantHover $vr
            $vr.add_MouseLeftButtonUp({
                param($src, $e)
                try {
                    if ($loStato.Chiudi) { & $loStato.Chiudi $false }
                    else { $ilPop.IsOpen = $false }
                    & $ilAccendi $false
                    & $ilMostra $codice
                    if ($ilCambia) { & $ilCambia $codice }
                } catch {
                    # an error here means the click did nothing: into the log,
                    # not into nowhere
                    $log = Get-Command Write-SlantNote -ErrorAction SilentlyContinue
                    if ($log) { & $log "picker: entry $codice did not answer: $($_.Exception.Message)" }
                }
            }.GetNewClosure())
            [void]$lista.Children.Add($vr)
            [void]$righe.Add($sp)
        }
        # the widest cell of every column, then that width in every row
        $infinito = New-Object System.Windows.Size([double]::PositiveInfinity, [double]::PositiveInfinity)
        $larghe = @(0.0, 0.0, 0.0, 0.0)
        foreach ($sp in $righe) {
            foreach ($cella in $sp.Children) {
                $col = [System.Windows.Controls.Grid]::GetColumn($cella)
                $cella.Measure($infinito)
                if ($cella.DesiredSize.Width -gt $larghe[$col]) { $larghe[$col] = $cella.DesiredSize.Width }
            }
        }
        foreach ($sp in $righe) {
            for ($c = 0; $c -lt 4; $c++) {
                $sp.ColumnDefinitions[$c].Width = New-Object System.Windows.GridLength([Math]::Ceiling($larghe[$c]))
            }
        }
    }.GetNewClosure()

    # The popup is a window of the system: left to itself it goes out of the
    # application's window, to the right and downwards, because the button that
    # opens it sits at the top right. Before it opens, how big it wants to be is
    # measured, where the button sits inside the window is read, and it is moved
    # by as much as it takes to stay inside. No placement delegates: a callback
    # built from a scriptblock does not run while the runspace is busy.
    $sistema = {
        $fin = [System.Windows.Window]::GetWindow($btn)
        if (-not $fin) { return }
        $margine = 10.0
        $cornice.MaxHeight = [double]::PositiveInfinity
        $cornice.Measure((New-Object System.Windows.Size([double]::PositiveInfinity, [double]::PositiveInfinity)))
        $vuole = $cornice.DesiredSize
        $dove = $btn.TransformToAncestor($fin).Transform((New-Object System.Windows.Point(0, 0)))
        $largo = $fin.ActualWidth
        $alto = $fin.ActualHeight
        # A list taller than the room it has scrolls, and a list that scrolls
        # brings its bar with it: that width has to be counted BEFORE deciding
        # where the dropdown goes, or it runs over to the right by those pixels.
        # With five entries it did not happen, with forty it does.
        $stanza = [Math]::Max($alto - ($dove.Y + $btn.ActualHeight) - $margine, $dove.Y - $margine)
        if ($MaxHeight -gt 0 -and $stanza -gt $MaxHeight) { $stanza = $MaxHeight }
        if ($vuole.Height -gt $stanza) {
            $vuole = New-Object System.Windows.Size(
                ($vuole.Width + [System.Windows.SystemParameters]::VerticalScrollBarWidth), $vuole.Height)
        }
        # across: the dropdown starts under the button, and if its right edge
        # would go outside it is pulled back until it fits
        $dx = 0.0
        $destra = $dove.X + $vuole.Width
        if ($destra -gt ($largo - $margine)) { $dx = -($destra - ($largo - $margine)) }
        if (($dove.X + $dx) -lt $margine) { $dx = $margine - $dove.X }
        # down: under the button if it fits, above it otherwise; and if it fits
        # neither above nor below, it is shortened and scrolls
        $stacco = 4.0
        $bordo = $cornice.Margin.Top + $cornice.Margin.Bottom
        $sotto = $alto - ($dove.Y + $btn.ActualHeight) - $margine
        $sopra = $dove.Y - $margine
        $inSu = ($vuole.Height -gt $sotto -and $sopra -gt $sotto)
        $tetto = $(if ($inSu) { $sopra } else { $sotto })
        if ($tetto -lt 80) { $tetto = 80 }
        # MaxHeight is the frame's own height, and the room measured here is the
        # popup's: the frame, the margin that carries its shadow, and the gap it
        # sits away from the button by. Setting the one straight from the other
        # put the last rows of a long list under the edge of the window, by
        # exactly those two. With five entries the list was shorter than the
        # room and it never showed; with forty it does.
        $altezza = [Math]::Max(60, $tetto - $bordo - $stacco)
        if ($MaxHeight -gt 0 -and $altezza -gt $MaxHeight) { $altezza = $MaxHeight }
        $cornice.MaxHeight = $altezza
        # and going up, the popup is hung from its own bottom edge, so where it
        # starts follows from the height it ends up with and not from the height
        # it asked for
        $dy = $stacco
        if ($inSu) {
            $dy = -($btn.ActualHeight + $stacco +
                    [Math]::Min($vuole.Height, ($altezza + $bordo)))
        }
        $pop.HorizontalOffset = $dx
        $pop.VerticalOffset = $dy
    }.GetNewClosure()

    $chiudi = {
        param([bool]$subito = $false)
        $stato.Giu = $false
        & $accendi $false
        if (-not $pop.IsOpen) { return }
        if ($subito) {
            $stato.Chiudendo = $false
            $chiusura.Stop()
            $pop.IsOpen = $false
            $cornice.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
            $cornice.Opacity = 1.0
            return
        }
        if ($stato.Chiudendo) { return }
        $stato.Chiudendo = $true
        & $esce
    }.GetNewClosure()

    $stato.Chiudi = $chiudi

    # The click outside. The popup no longer takes the mouse, so it is the
    # window that recognises it: a handler on the way down, which goes before
    # anyone else, and three cases. On the button it does nothing, because the
    # button already knows what it has to do and this would be the work twice
    # over (closed from here, opened again by it, which is exactly the fault from
    # before). Inside the dropdown it does nothing, because that is a choice.
    # Outside both, it closes. The handlers are hooked up on the first opening
    # and not at construction: before that the window is not there yet, and a
    # dropdown nobody ever opened needs none of it.
    $aggancia = {
        if ($stato.Agganciato) { return }
        $fin = [System.Windows.Window]::GetWindow($btn)
        if ($null -eq $fin) { return }
        $stato.Agganciato = $true
        $ilBtn = $btn
        $laCornice = $cornice
        $loStato = $stato
        $ilChiudi = $chiudi
        # Every handler ends with GetNewClosure, and that is not a detail: a
        # scriptblock passed as a delegate without a closure is run in the
        # script's scope, where these variables do not exist. It raises nothing,
        # reads $null, and the click outside does not close the dropdown: which
        # is exactly what it used to do.
        $fuoriClic = {
            param($src, $e)
            try {
                if (-not $loStato.Giu) { return }
                if (Test-SlantVisualAncestor $e.OriginalSource $ilBtn) { return }
                if (Test-SlantVisualAncestor $e.OriginalSource $laCornice) { return }
                & $ilChiudi $false
            } catch { }
        }.GetNewClosure()
        $fin.AddHandler([System.Windows.UIElement]::PreviewMouseDownEvent,
                        [System.Windows.Input.MouseButtonEventHandler]$fuoriClic, $true)
        # Escape closes it the way it closes everything else in this window, and
        # the key stops here: otherwise it would close the view underneath too
        $viaCol = {
            param($src, $e)
            try {
                if ($loStato.Giu -and $e.Key -eq 'Escape') { & $ilChiudi $false; $e.Handled = $true }
            } catch { }
        }.GetNewClosure()
        $fin.AddHandler([System.Windows.UIElement]::PreviewKeyDownEvent,
                        [System.Windows.Input.KeyEventHandler]$viaCol, $true)
        # a dropdown is anchored to its button: if the window moves, resizes or
        # goes to the back, it would be left hanging in the air
        $viaSubito = { try { if ($loStato.Giu) { & $ilChiudi $true } } catch { } }.GetNewClosure()
        $fin.add_Deactivated($viaSubito)
        $fin.add_LocationChanged($viaSubito)
        $fin.add_SizeChanged($viaSubito)
    }.GetNewClosure()

    $apri = {
        $stato.Chiudendo = $false
        $chiusura.Stop()
        # The state goes up first, before anything is built: if a row will not
        # draw, the dropdown stays open and wrong instead of staying shut and
        # looking dead to the click. An error here used to end up in the button's
        # catch and the dropdown never opened again, without saying anything to
        # anybody.
        $stato.Giu = $true
        # OnOpen BEFORE filling: whoever uses it remakes the entries with
        # SetItems, which empties the list and marks it to be built again.
        # Filling first, that emptying arrived afterwards and the dropdown opened
        # empty, every time.
        if ($OnOpen) { try { & $OnOpen } catch { } }
        try { & $riempi } catch {
            $log = Get-Command Write-SlantNote -ErrorAction SilentlyContinue
            if ($log) { & $log "picker: the list will not build: $($_.Exception.Message)" }
        }
        if ($Footer) {
            try {
                $el = & $Footer
                $piede.Content = $el
                if ($lista.Children.Contains($piede)) { $lista.Children.Remove($piede) }
                if ($el) { [void]$lista.Children.Add($piede) }
            } catch {
                if ($lista.Children.Contains($piede)) { $lista.Children.Remove($piede) }
                $log = Get-Command Write-SlantNote -ErrorAction SilentlyContinue
                if ($log) { & $log "picker: the footer will not build: $($_.Exception.Message)" }
            }
        }
        try { & $sistema } catch { }
        & $aggancia
        # the lit background follows the current choice, which can have been
        # changed after the list was already built
        try {
            foreach ($r in @($lista.Children)) {
                if ("$($r.Tag)" -eq '__footer__') { continue }
                $suo = ("$($r.Tag)" -eq "$($stato.Code)")
                $r.Background = $(if ($suo) { $bc.ConvertFromString($pal.Panel3) }
                                  else { [System.Windows.Media.Brushes]::Transparent })
            }
        } catch { }
        if ($pop.IsOpen) { & $entra }   # it was closing: back in from where it was
        else { $pop.IsOpen = $true }
        & $accendi $true
        # and it brings itself into view, which in a list that scrolls is the
        # difference between finding yourself and looking for yourself
        try {
            $sua = @($lista.Children | Where-Object { "$($_.Tag)" -eq "$($stato.Code)" })[0]
            if ($sua) { [void]$sua.BringIntoView() }
        } catch { }
    }.GetNewClosure()

    # On the press and not on the release: a release also reaches whatever was
    # dragged over with the button already down, and a button that opens that way
    # opens when nobody asked it to.
    $btn.add_PreviewMouseLeftButtonDown({
        param($src, $e)
        try {
            if ($stato.Giu) { & $chiudi $false } else { & $apri }
            $e.Handled = $true
        } catch { }
    }.GetNewClosure())

    # whoever closes the popup, even going around everything above, leaves the
    # button unlit and the state clean
    $pop.add_Closed({
        $stato.Giu = $false
        $stato.Chiudendo = $false
        & $accendi $false
    }.GetNewClosure())

    & $mostra $Current

    $picker = [PSCustomObject]@{ Element = $radice; Popup = $pop }
    $picker | Add-Member -MemberType ScriptMethod -Name Code -Value { return "$($stato.Code)" }.GetNewClosure()
    # The logical state: true from the moment it opens to the moment it is
    # closed. Popup.IsOpen stays true for the 130 ms the way out is animating, so
    # whoever wants to know whether the dropdown is down asks this.
    $picker | Add-Member -MemberType ScriptMethod -Name IsDown -Value { return [bool]$stato.Giu }.GetNewClosure()
    $picker | Add-Member -MemberType ScriptMethod -Name Close -Value {
        param([bool]$subito = $true)
        & $chiudi $subito
    }.GetNewClosure()
    $picker | Add-Member -MemberType ScriptMethod -Name Toggle -Value {
        if ($stato.Giu) { & $chiudi $false } else { & $apri }
    }.GetNewClosure()
    $picker | Add-Member -MemberType ScriptMethod -Name Set -Value {
        param([string]$code)
        & $mostra $code
    }.GetNewClosure()
    # the entries change when what they describe changes: one that was not set
    # up before and is now has to stop saying "needs setup" without the window
    # being opened again
    $picker | Add-Member -MemberType ScriptMethod -Name SetItems -Value {
        param([array]$voci, [string]$code = "")
        $stato.Voci = @($voci)
        $stato.Riempita = $false
        $lista.Children.Clear()
        & $mostra $(if ($code) { $code } else { $stato.Code })
    }.GetNewClosure()
    # to warm the list once the window has drawn: whoever opens the window does
    # it after the first render, the way a scan of the folders is done
    $picker | Add-Member -MemberType ScriptMethod -Name Warm -Value { & $riempi }.GetNewClosure()
    # The first opening of a popup costs a quarter of a second more than the
    # ones after it: the window of the popup and its first layout. Prime pays
    # it at a moment chosen by the application (the wait while it starts),
    # opening the dropdown with its frame invisible and closing it at once, so
    # that the first click of the person is as quick as the tenth. It does
    # nothing if the dropdown is down, or if the button is not in a window yet.
    $picker | Add-Member -MemberType ScriptMethod -Name Prime -Value {
        if ($stato.Giu -or $pop.IsOpen) { return }
        if ($null -eq [System.Windows.Window]::GetWindow($btn)) { return }
        try {
            & $riempi
            # the footer too, the way an opening puts it in: it is part of what
            # the first opening would otherwise build
            if ($Footer) {
                try {
                    $el = & $Footer
                    $piede.Content = $el
                    if ($el -and -not $lista.Children.Contains($piede)) { [void]$lista.Children.Add($piede) }
                } catch { }
            }
            try { & $sistema } catch { }
            $cornice.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
            $cornice.Opacity = 0.0
            $pop.IsOpen = $true
            $cornice.UpdateLayout()
        } catch { }
        try { $pop.IsOpen = $false } catch { }
        $cornice.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
        $cornice.Opacity = 1.0
        $stato.Giu = $false
        $stato.Chiudendo = $false
    }.GetNewClosure()
    # What the button says, from outside: the main word and a second, fainter
    # one (an empty main word goes back to the entry's tag). The pill of an
    # engine says the model and the level of reasoning of the session in front.
    $picker | Add-Member -MemberType ScriptMethod -Name SetCaption -Value {
        param([string]$main, [string]$sub = "")
        $stato.Caption = "$main"
        $stato.Sub = "$sub"
        & $mostra $stato.Code
    }.GetNewClosure()
    $picker | Add-Member -MemberType ScriptMethod -Name Caption -Value { return "$($sigla.Text)" }.GetNewClosure()
    $picker | Add-Member -MemberType ScriptMethod -Name SubCaption -Value { return "$($seconda.Text)" }.GetNewClosure()
    # A button that keeps one width whatever it says: given every caption and
    # every second word it can show, it takes the width of the widest pair, so
    # that changing model or level does not move the row it sits in, and no
    # caption is cut. Returns the width it set.
    $picker | Add-Member -MemberType ScriptMethod -Name FitCaptions -Value {
        param([string[]]$mains, [string[]]$subs)
        $misura = {
            param($tb, [string]$t)
            if (-not $t) { return 0.0 }
            $ppd = 1.0
            try { $ppd = [System.Windows.Media.VisualTreeHelper]::GetDpi($tb).PixelsPerDip } catch { }
            $tf = [System.Windows.Media.Typeface]::new($tb.FontFamily, $tb.FontStyle, $tb.FontWeight, $tb.FontStretch)
            $ft = [System.Windows.Media.FormattedText]::new($t, [System.Globalization.CultureInfo]::CurrentUICulture,
                [System.Windows.FlowDirection]::LeftToRight, $tf, $tb.FontSize, [System.Windows.Media.Brushes]::Black, $ppd)
            return [double]$ft.WidthIncludingTrailingWhitespace
        }
        $wm = 0.0
        foreach ($m in @($mains)) { $wm = [Math]::Max($wm, [double](& $misura $sigla "$m")) }
        $ws = 0.0
        foreach ($s in @($subs)) { $ws = [Math]::Max($ws, [double](& $misura $seconda "$s")) }
        $btn.MinWidth = 0
        $btn.Measure([System.Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
        $nat = $btn.DesiredSize.Width
        $ora = [double](& $misura $sigla "$($sigla.Text)")
        if ($seconda.Visibility -eq 'Visible') { $ora += [double](& $misura $seconda "$($seconda.Text)") + $seconda.Margin.Left }
        $serve = $wm + $(if ($ws -gt 0) { $ws + $seconda.Margin.Left } else { 0.0 })
        $btn.MinWidth = [Math]::Ceiling([Math]::Max($nat, $nat - $ora + $serve) + 2)
        return $btn.MinWidth
    }.GetNewClosure()
    return $picker
}

# A language chooser is this picker with a flag for an icon.

# ── the splash, for the seconds before an application is ready ─────────────
# An application that reads a folder before it can show anything has a few
# seconds with nothing to show. Hiding the window until then is worse than
# showing it: the window is the proof that the click worked. So the window
# opens at once and wears this over its body: the window itself, empty, in
# the palette's own surface, with the brand in the middle of a ring that fills
# as the work goes. The page is not shown through it while it is being put
# together; it is uncovered when the work is done, sharp and standing still,
# as the empty window thins out over --t-reveal. A wait in the middle of work is
# the other case (-Veil): there the page stays in sight under the scrim.
#
# None of it is drawn on the application's thread. WPF beats its animations
# on the Dispatcher and not on the composition thread, so a load that holds
# the thread stops every animation the window has; the splash therefore draws
# on a thread of its own, through a HostVisual, and SlantUI.Splash.cs is
# where that is explained and done.
#
# The ring is the measure: one arc from twelve o'clock, and the thin bar under
# the line fills with it, the same fraction drawn straight (SlantBar), so a
# load that can be measured shows one way of loading and not two. The arc keeps
# the pace of the time the load is expected to take (-ExpectedMs) and the
# announced steps only nudge it. A wait with nothing to measure (-Busy) turns
# the ring, and its bar becomes the pulse: two lozenges crossing it, with no
# scale and no beginning, saying only that something is still going on.
#
#     $splash = Show-SlantSplash -Chrome $chrome -Logo $svg -Text 'starting'
#     $splash.SetProgress(0.4, 'reading the folders')
#     $splash.Hide()
#
# The logo is read as vector art when there is any: pass an .svg, or a raster
# with an .svg of the same name beside it, and the brand is drawn at the size
# the ring gives it instead of being a picture scaled down to it.

function New-SlantArcGeometry {
    <#  .SYNOPSIS  A stroked arc of a circle, from twelve o'clock, clockwise.
        .PARAMETER Radius   The radius, in pixels.
        .PARAMETER From     Where the arc starts, as a turn (0 is the top).
        .PARAMETER Sweep    How much of the turn it covers, 0 to 1.
        .PARAMETER Offset   Where the circle's box starts. Half the stroke
                            width, usually: a stroke is drawn astride its
                            geometry, so an arc drawn from zero loses half a
                            stroke off the right and the bottom of the box
                            that holds it.  #>
    param([double]$Radius, [double]$From = 0.0, [double]$Sweep = 1.0, [double]$Offset = 0.0)
    Initialize-SlantWpf
    $sweep = [Math]::Max(0.0, [Math]::Min(0.9999, $Sweep))
    $a0 = ($From - 0.25) * 2 * [Math]::PI
    $a1 = ($From + $sweep - 0.25) * 2 * [Math]::PI
    $cx = $Offset + $Radius
    $p0 = New-Object System.Windows.Point(($cx + $Radius * [Math]::Cos($a0)),
                                          ($cx + $Radius * [Math]::Sin($a0)))
    $p1 = New-Object System.Windows.Point(($cx + $Radius * [Math]::Cos($a1)),
                                          ($cx + $Radius * [Math]::Sin($a1)))
    $fig = New-Object System.Windows.Media.PathFigure
    $fig.StartPoint = $p0
    $fig.IsClosed = $false
    $arc = New-Object System.Windows.Media.ArcSegment
    $arc.Point = $p1
    $arc.Size = New-Object System.Windows.Size($Radius, $Radius)
    $arc.SweepDirection = 'Clockwise'
    $arc.IsLargeArc = ($sweep -gt 0.5)
    [void]$fig.Segments.Add($arc)
    $geo = New-Object System.Windows.Media.PathGeometry
    [void]$geo.Figures.Add($fig)
    return $geo
}

$script:SlantSplashReady = $false

function Initialize-SlantSplash {
    <#  .SYNOPSIS  Compile the splash's drawing thread, once per machine.

        The DLL lives in the user's local data, not next to the module: a
        module can sit on a synced drive, and a synced drive locks a DLL that
        is loaded, so the next build fails with "access denied".  #>
    if ($script:SlantSplashReady) { return $true }
    try {
        if ('SlantSplashCore' -as [type]) { $script:SlantSplashReady = $true; return $true }
    } catch { }
    $src = Join-Path $PSScriptRoot 'SlantUI.Splash.cs'
    if (-not (Test-Path -LiteralPath $src)) { return $false }
    $dir = Join-Path $env:LOCALAPPDATA 'SlantUI'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    # The name carries a stamp of the source, and that is not a flourish: a DLL
    # another window of the same application already has loaded cannot be
    # written over, so after an edit the build failed with "access denied" and
    # the second window came up with no splash at all. A path nobody has opened
    # yet is never in use, and the stamp changes only when the source does.
    $f = Get-Item -LiteralPath $src
    $stamp = "{0:x}{1:x}" -f $f.Length, ($f.LastWriteTimeUtc.Ticks -band 0xFFFFFFFF)
    $dll = Join-Path $dir "SlantUI.Splash.$stamp.dll"
    if (-not (Test-Path -LiteralPath $dll)) {
        $refs = @('WindowsBase', 'PresentationCore', 'PresentationFramework', 'System.Xaml')
        try { Add-Type -Path $src -OutputAssembly $dll -ReferencedAssemblies $refs -ErrorAction Stop }
        catch { try { Add-Type -Path $src -OutputAssembly $dll -ErrorAction Stop } catch { } }
    }
    if (-not (Test-Path -LiteralPath $dll)) {
        # last resort: a build of an older source. An application with an old
        # splash is better off than one with none.
        $prima = @(Get-ChildItem -LiteralPath $dir -Filter 'SlantUI.Splash*.dll' -ErrorAction SilentlyContinue |
                   Sort-Object LastWriteTime -Descending)
        if ($prima.Count -eq 0) { return $false }
        $dll = $prima[0].FullName
    }
    try { [void][Reflection.Assembly]::LoadFrom($dll) } catch { return $false }
    # the earlier builds go when they can: one another window still holds stays
    # where it is, and nothing about that matters
    foreach ($v in @(Get-ChildItem -LiteralPath $dir -Filter 'SlantUI.Splash*.dll' -ErrorAction SilentlyContinue |
                     Where-Object { $_.FullName -ne $dll })) {
        try { Remove-Item -LiteralPath $v.FullName -Force -ErrorAction Stop } catch { }
    }
    $script:SlantSplashReady = $true
    return $true
}

# Where the host goes in a window this library did not dress. A window holds
# one child, so the screen has to share it with whatever is already inside: a
# Panel takes another child and the screen goes on top of the rest, and
# anything else is wrapped in a Grid that can. An empty window gets the Grid
# too, and a window that already holds a Panel is left exactly as it was.
function Get-SlantSplashHost($Window) {
    $inside = $Window.Content
    if ($inside -is [System.Windows.Controls.Panel]) { return $inside }
    $grid = New-Object System.Windows.Controls.Grid
    if ($null -ne $inside) {
        $Window.Content = $null
        if ($inside -is [System.Windows.UIElement]) { [void]$grid.Children.Add($inside) }
        else {
            $slot = New-Object System.Windows.Controls.ContentControl
            $slot.Content = $inside
            [void]$grid.Children.Add($slot)
        }
    }
    $Window.Content = $grid
    return $grid
}

# A size that has not been given yet reads as NaN, and NaN is not a size.
function Get-SlantUsableSize([double]$v) {
    if ([double]::IsNaN($v) -or [double]::IsInfinity($v)) { return 0.0 }
    return $v
}

function Show-SlantSplash {
    <#  .SYNOPSIS  Cover an application's body while it gets ready.

        It comes in two forms, and they draw the same screen.

        With -Chrome it covers the body of a window this library dressed, and
        the window is seen EMPTY under the band: the palette's own surface,
        opaque, and the strip under the band's thin half the same colour. The
        band is left sharp so the window can still be moved and closed while
        it loads. Hide hands the window over to the page in one long movement:
        the ring grows a little and fades, and the empty window thins out over
        the page, uncovered sharp and still. With -Veil the page stays in sight
        instead, out of focus under the scrim: that is for a wait in the middle
        of work, where the page is the person's work and must not vanish.

        With -Window it covers a bare System.Windows.Window and nothing else:
        no band, no blur, the screen on its own. That form is for the seconds
        before an application exists, when whatever starts it wants this on
        screen the moment the icon is clicked. Pair it with -Busy and the ring
        turns; the application then puts its own up in the same mode a moment
        later, and between the two there is no jump, because they are the same
        screen drawn by the same code.

        .PARAMETER Chrome   What Install-SlantWindow returned.
        .PARAMETER Window   A bare window to cover instead of a chrome. Its
                            content is left where it is and the screen is laid
                            over it.
        .PARAMETER Palette  Which palette to draw in, with -Window. The default
                            palette if nothing is named. A chrome carries its
                            own and does not take this.
        .PARAMETER Logo     A path to an .svg, to an image, or an ImageSource.
                            The band's own logo if nothing is passed and there
                            is a band. A vector is read as paths and drawn at
                            the ring's size; a raster with an .svg of the same
                            name beside it is read from the .svg.
        .PARAMETER Text     The first line under the ring.
        .PARAMETER Blur     How far the page behind goes out of focus: the
                            metric --blur unless an application asks for its
                            own. It belongs to the -Chrome form: a bare window
                            has nothing behind the screen to blur.
        .PARAMETER Veil     Keep the page in sight under the scrim, for a wait
                            in the middle of work. -Chrome form only.
        .PARAMETER Size     The outer size of the ring.
        .PARAMETER Busy     A wait with nothing to measure: no figure, and the
                            ring turns instead of filling. The bar underneath
                            stays, because that is the one thing such a wait
                            has to say. The first announced step turns it back
                            into a measure.
        .PARAMETER NoBar    The ring alone: no bar under the line while it
                            measures, no shuttle while it turns. Its slot stays,
                            so the ring sits where it always does.
        .PARAMETER ExpectedMs  How long the whole fill is expected to take. The
                            arc keeps that pace, and the announced steps only
                            nudge it (half again faster behind them, half as
                            fast ahead), so it never stops and never races. An
                            application can pass how long its last start took.
                            Without it, eight seconds.
        .PARAMETER Motion   How the brand moves while the screen is up:
                            'none' (the default, a still mark), 'breathe' (each
                            part out along its own line and back, in turns),
                            'pulse' (all of them in step) or 'flow' (the parts
                            fly in and land in six tenths of a second, then a
                            wave lifts them in turn every 1.8 seconds; a window
                            shown covered passes Wait and calls
                            .Core.MotionFromNow() when it is uncovered, so the
                            entrance is seen whole and nothing before it), or
                            'spin' (a mark drawn as a cube, three faces round
                            a corner and a disc over it, turns about its
                            vertical axis with the tilt it was drawn with,
                            from the mark itself, the disc riding on that
                            corner like a ball; Wait holds it still until
                            MotionFromNow; a mark of any other shape gets
                            'flow'). The parts are read
                            off the drawing: its top-level shapes, each moving
                            on the line from the hub (the shape sitting on the
                            middle, which holds still) through its centroid. A
                            raster has no parts and stands still. Hide brings
                            the parts home before the fade, except for 'spin':
                            there the fade starts at once and the cube slows
                            to a stop inside it, in a second, never faster than
                            it was going and never back.
        .PARAMETER MotionOptions  The numbers of the preset, all optional:
                            Period (seconds, 2.4), Offset and Amplitude
                            (fractions of the mark's height, 0.0335 each, so
                            the distance runs from 0 to 0.067 of it), Stagger
                            (degrees between one part and the next, a full turn
                            shared out for 'breathe'), Still (part numbers, in
                            drawing order from 0, that never move), Centre (the
                            part the lines start from, when the hub should not
                            be found by itself), Arrive (ms for the parts to
                            open when the screen comes up, 420), Settle (ms
                            for them to come home before it goes, 260) and
                            Curve ('sine', or 'smooth', which rests a moment
                            at either end of the movement, like a breath), and
                            for 'flow' Wait ($true: nothing of the mark until
                            .Core.MotionFromNow(), two seconds at most). For
                            'spin' Period is one turn (3 s), Arrive the time to
                            come up to speed (400), Direction 1 or -1, and Wait
                            holds the mark still until MotionFromNow; Settle
                            is not read, because nothing waits for it.

        .EXAMPLE
            $splash = Show-SlantSplash -Chrome $chrome -Logo .\brand.svg -Text 'starting'
            $splash.SetProgress(0.4, 'reading the folders')
            $splash.Hide()

        .EXAMPLE
            # before there is an application to dress
            $splash = Show-SlantSplash -Window $w -Logo .\brand.png -Busy -Text 'starting'
            $splash.Hide(190)

        .EXAMPLE
            # a mark in parts that breathes while the application loads, with
            # a slower cycle and the second part held still
            $splash = Show-SlantSplash -Chrome $chrome -Logo .\brand.svg -Motion breathe `
                                       -MotionOptions @{ Period = 3.2; Still = @(1) }

        .OUTPUTS  An object with SetProgress(fraction, text), SetText(text),
                  SetExpected(ms), SetBusy(on), IsBusy(), Draw(fraction),
                  Hide([ms]), Snapshot(scale), Visible, and Core, whose
                  MotionFromNow() lets a held 'flow' entrance go. Hide() with no length takes
                  the library's: --t-reveal for an empty window, a fifth of a
                  second under a veil or on a bare window.  #>
    [CmdletBinding(DefaultParameterSetName = 'Chrome')]
    param(
        [Parameter(ParameterSetName = 'Chrome', Mandatory = $true, Position = 0)]$Chrome,
        [Parameter(ParameterSetName = 'Window', Mandatory = $true)][System.Windows.Window]$Window,
        [Parameter(ParameterSetName = 'Window')][string]$Palette = "",
        $Logo = $null,
        [string]$Text = "",
        [Parameter(ParameterSetName = 'Chrome')][double]$Blur = -1,
        [Parameter(ParameterSetName = 'Chrome')][switch]$Veil,
        [double]$Size = 132,
        [switch]$Busy,
        [switch]$NoBar,
        [double]$ExpectedMs = 0,
        [ValidateSet('none', 'breathe', 'pulse', 'flow', 'spin')][string]$Motion = 'none',
        [hashtable]$MotionOptions = @{}
    )
    Initialize-SlantWpf
    if (-not (Initialize-SlantSplash)) { throw "SlantUI: the splash's drawing thread would not build" }
    if ($Blur -lt 0) { $Blur = [double](Get-SlantMetric 'blur') }

    $nuda = ($PSCmdlet.ParameterSetName -eq 'Window')
    # empty: the window is seen with nothing in it, which is every form but a
    # veil over a page left in sight
    $vuota = -not $Veil
    $sotto = $null
    $sfoca = $null
    $striscia = $null
    if ($nuda) {
        $wpf = (Get-SlantPalette $Palette).Wpf
        $shell = Get-SlantSplashHost $Window
        $Blur = 0
    } else {
        $wpf = (Get-SlantPalette $Chrome.Palette).Wpf
        $shell = $Chrome.Body
        # The strip under the band's thin half is the bar's own fill, and while
        # the window is empty it is part of the empty window: in the bar's
        # colour it would be a line across the top belonging to nothing. It
        # takes the ground's colour now, on a brush of its own that Hide
        # carries back to the bar's colour as the page arrives.
        if ($vuota -and $null -ne $Chrome.Element) {
            $vuotoC = [System.Windows.Media.ColorConverter]::ConvertFromString("$($wpf['surface-0'])")
            $striscia = [PSCustomObject]@{
                Bar   = $Chrome.Element
                Was   = $Chrome.Element.Background
                Brush = New-Object System.Windows.Media.SolidColorBrush $vuotoC
            }
            $Chrome.Element.Background = $striscia.Brush
            try { $Chrome.HeldStrip = $striscia } catch { }
        }

        # the application's own content is the second row of the shell; the band
        # stays sharp and its buttons stay live, so the window can still be moved
        # or closed while it loads
        foreach ($child in $shell.Children) {
            if ([System.Windows.Controls.Grid]::GetRow($child) -eq 1) { $sotto = $child; break }
        }
        $sfoca = New-Object System.Windows.Media.Effects.BlurEffect
        $sfoca.Radius = 0
        $sfoca.KernelType = 'Gaussian'
        $sfoca.RenderingBias = 'Performance'
        # Under an empty window the page is not seen at all, so it is not
        # drawn at all: hidden, it keeps its layout and costs the compositor
        # nothing. Blurred under an opaque surface it was drawn and blurred
        # whole on every frame of the ring, on the one render thread the ring
        # shares with it, and on a page being built that was the ring missing
        # frames for a second and more (measured on 2026-11-05: gaps of 1,2 and
        # 1,8 s while the application filled its page). It comes back, blurred,
        # when Hide begins the reveal. Under a veil the page is in sight, and
        # there it is blurred from the start.
        if ($null -ne $sotto) {
            if ($vuota) { $sotto.Visibility = 'Hidden' } else { $sotto.Effect = $sfoca }
        }
    }

    # The brand. It is read here, once, and handed over frozen: a frozen
    # Freezable is the one kind of drawing that crosses threads, and from a
    # vector it means the mark is drawn at the size the ring gives it instead
    # of being a 1385 pixel picture squeezed down to 68 points. What cannot be
    # frozen travels as a path and the drawing thread decodes its own copy,
    # because an ImageSource belongs to the thread that built it.
    $arte = $null
    $quale = ""
    if ($Logo -is [System.Windows.Media.ImageSource]) {
        $arte = $Logo
    } elseif ("$Logo") {
        $quale = "$Logo"
        $arte = Get-SlantArtSource -Path "$Logo"
    } elseif (-not $nuda -and $null -ne $Chrome.Logo -and
              $Chrome.Logo.Background -is [System.Windows.Media.ImageBrush]) {
        # nothing was passed: the band is already wearing the application's
        # mark, and when that is vector art it is exactly what this wants
        try {
            $sorgente = $Chrome.Logo.Background.ImageSource
            if ($sorgente -is [System.Windows.Media.DrawingImage]) { $arte = $sorgente }
            elseif ($sorgente -and $sorgente.UriSource) { $quale = $sorgente.UriSource.LocalPath }
        } catch { }
    }
    if ($null -ne $arte -and -not $arte.IsFrozen) {
        try { $arte = $arte.Clone(); $arte.Freeze() } catch { $arte = $null }
    }

    # what is behind the ring: the window's own surface, or the scrim over a
    # page left in sight
    $fondo = $(if ($vuota) { "$($wpf['surface-0'])" } else { "$($wpf['scrim'])" })
    $core = New-Object SlantSplashCore(
        "$($wpf['accent'])", "$($wpf['control-active'])", $fondo, "$($wpf['text-3'])",
        $Size, $quale, "Segoe UI")

    if ($null -ne $arte) { try { $core.SetLogoSource($arte) } catch { } }
    if ($Busy) { try { $core.SetBusy($true) } catch { } }
    if ($NoBar) { try { $core.SetBar($false) } catch { } }
    if ($ExpectedMs -gt 0) { try { $core.SetExpected($ExpectedMs) } catch { } }
    # The movement is read and sent before the thread starts, like the waiting
    # mode, so the first frame already has it. A build of the drawing thread
    # older than SlantMotion is the last resort Initialize-SlantSplash can fall
    # back to; there the type is missing and the mark stands still, as it did.
    if ($Motion -ne 'none') {
        try {
            $moto = New-Object SlantMotion
            $moto.Preset = $Motion
            foreach ($k in @('Period', 'Offset', 'Amplitude', 'Stagger')) {
                if ($MotionOptions.ContainsKey($k) -and $null -ne $MotionOptions[$k]) {
                    $moto.$k = [double]$MotionOptions[$k]
                }
            }
            foreach ($k in @('Centre', 'Arrive', 'Settle', 'Direction')) {
                if ($MotionOptions.ContainsKey($k) -and $null -ne $MotionOptions[$k]) {
                    $moto.$k = [int]$MotionOptions[$k]
                }
            }
            if ($MotionOptions.ContainsKey('Still') -and $null -ne $MotionOptions['Still']) {
                $ferme = @($MotionOptions['Still'] | ForEach-Object { [int]$_ })
                $moto.Still = [int[]]$ferme
            }
            if ($MotionOptions.ContainsKey('Curve') -and $null -ne $MotionOptions['Curve']) {
                $moto.Curve = "$($MotionOptions['Curve'])"
            }
            if ($MotionOptions.ContainsKey('Wait') -and $null -ne $MotionOptions['Wait']) {
                $moto.Wait = [bool]$MotionOptions['Wait']
            }
            $core.SetMotion($moto)
        } catch {
            Write-SlantNote "splash: the mark will stand still ($($_.Exception.Message))"
        }
    }

    $ospite = New-Object SlantVisualHost($core.Host)
    if ($nuda) {
        # over everything that is already in there, and across all of it: a
        # Grid puts a child with no row and no column in the first cell, which
        # in a laid out window is a corner of it and not the window
        if ($shell -is [System.Windows.Controls.Grid]) {
            [System.Windows.Controls.Grid]::SetRow($ospite, 0)
            [System.Windows.Controls.Grid]::SetColumn($ospite, 0)
            [System.Windows.Controls.Grid]::SetRowSpan($ospite,
                [Math]::Max(1, $shell.RowDefinitions.Count))
            [System.Windows.Controls.Grid]::SetColumnSpan($ospite,
                [Math]::Max(1, $shell.ColumnDefinitions.Count))
        }
        [System.Windows.Controls.Panel]::SetZIndex($ospite, 2147483000)
    } else {
        [System.Windows.Controls.Grid]::SetRow($ospite, 1)
    }
    [void]$shell.Children.Add($ospite)
    $shell.UpdateLayout()

    # The first frame has to be in the right place already, or the ring is seen
    # jumping to the middle. A window that has not been shown yet has no
    # measured size at all, and the bare form is called exactly then, so what
    # the window was asked to be stands in until the first layout corrects it.
    $largo = $ospite.ActualWidth
    $alto = $ospite.ActualHeight
    if ($largo -le 1) { $largo = $shell.ActualWidth }
    if ($nuda) {
        if ($alto -le 1) { $alto = $shell.ActualHeight }
        if ($largo -le 1) { $largo = Get-SlantUsableSize $Window.Width }
        if ($alto -le 1) { $alto = Get-SlantUsableSize $Window.Height }
        if ($largo -le 1) { $largo = Get-SlantUsableSize $Window.ActualWidth }
        if ($alto -le 1) { $alto = Get-SlantUsableSize $Window.ActualHeight }
        $largo = [Math]::Max(1, $largo)
        $alto = [Math]::Max(1, $alto)
    } else {
        if ($alto -le 1) { $alto = [Math]::Max(1, $shell.ActualHeight - 40) }
    }
    $core.Start($largo, $alto, $Text)

    # the host has no say in its own size, so it is told when the window
    # changes: the veil covers the body whatever the window does
    $ospite.add_SizeChanged({
        param($src, $e)
        try { $core.SetSize($e.NewSize.Width, $e.NewSize.Height) } catch { }
    }.GetNewClosure())

    # The blur is there from the first frame, and it is not animated in. It
    # used to be, and the animation was never seen: it starts in the very
    # moment the application takes the thread to load, and an effect lives on
    # that thread, so it froze a third of the way in. There is nothing to ease
    # into either, because a page that has not loaded yet is an empty page.
    # Going out is another matter, and that one is animated: by then the work
    # is done and the thread is free.
    if ($null -ne $sfoca) { $sfoca.Radius = $Blur }

    $splash = [PSCustomObject]@{
        Element = $ospite
        Core    = $core
        Percent = 0.0
        Visible = $true
        Blur    = $sfoca
        BlurMax = $Blur
        Under   = $sotto
        Shell   = $shell
        Text    = $Text
        Empty   = $vuota
        Strip   = $striscia
        Chrome  = $(if ($nuda) { $null } else { $Chrome })
    }

    $splash | Add-Member -MemberType ScriptMethod -Name SetProgress -Value {
        param([double]$frazione, [string]$testo = "")
        if ([double]::IsNaN($frazione)) { return }
        $this.Percent = [Math]::Max(0.0, [Math]::Min(1.0, $frazione))
        if ($testo) { $this.Text = "$testo" }
        if (-not $this.Visible) { return }
        try { $this.Core.SetProgress($this.Percent, $(if ($testo) { "$testo" } else { $null })) } catch { }
    }

    # for the callers that only move the ring, without a new line
    $splash | Add-Member -MemberType ScriptMethod -Name Draw -Value {
        param([double]$quanto)
        $this.SetProgress($quanto, "")
    }

    # the pace, said again later: a wait that learns how long it will take
    $splash | Add-Member -MemberType ScriptMethod -Name SetExpected -Value {
        param([double]$ms)
        try { $this.Core.SetExpected($ms) } catch { }
    }

    # the two modes can be swapped later too: a wait that at some point knows
    # how much is left stops turning and starts measuring
    $splash | Add-Member -MemberType ScriptMethod -Name SetBusy -Value {
        param([bool]$acceso)
        try { $this.Core.SetBusy($acceso) } catch { }
    }

    # and which of the two it is in now. An announced step ends the wait by
    # itself, so a caller that asked for one is not always still in it.
    $splash | Add-Member -MemberType ScriptMethod -Name IsBusy -Value {
        try { return [bool]$this.Core.Waiting } catch { return $false }
    }

    $splash | Add-Member -MemberType ScriptMethod -Name SetText -Value {
        param([string]$testo)
        $this.Text = "$testo"
        try { $this.Core.SetText("$testo") } catch { }
    }

    # what the drawing thread has on screen right now, for a screenshot: the
    # rest of the window renders itself, a HostVisual does not, because its
    # content lives somewhere else
    $splash | Add-Member -MemberType ScriptMethod -Name Snapshot -Value {
        param([double]$scala = 1.0)
        try { return $this.Core.Snapshot($scala) } catch { return $null }
    }

    # The handover. The screen goes on the drawing thread, so it is smooth
    # whatever the application is doing; the page is uncovered here (and under
    # a veil its blur goes), and it starts once the dispatcher has nothing left
    # queued, because a movement that begins under a busy thread is a movement
    # nobody sees.
    #
    # With no length given the length is the library's: --t-reveal when the
    # window was empty and the page is arriving, the long movement in which the
    # empty window thins out over it; a fifth of a second under a veil, where
    # the page was in sight all along, and on a bare window.
    $splash | Add-Member -MemberType ScriptMethod -Name Hide -Value {
        param([int]$ms = -1)
        if (-not $this.Visible) { return }
        $this.Visible = $false
        $me = $this
        $durata = $ms
        if ($durata -lt 0) {
            $durata = $(if ($this.Empty -and $null -ne $this.Under) {
                            [int](Get-SlantTokens).Times['t-reveal'] } else { 190 })
        }
        $lunga = ($this.Empty -and $durata -gt 0)
        $parti = {
            try {
                if ($null -ne $me.Under -and $me.Empty) {
                    # The page comes back for the reveal sharp, and the empty
                    # window thins out over it. It used to come back blurred
                    # and come into focus, and a blur over a whole page is a
                    # shader over every pixel of every frame: on a 4K screen
                    # the reveal ran at thirty frames a second (measured on
                    # 2026-11-05, a gap of 33 ms between every two frames).
                    # The veil, where the page is in sight all along, keeps it.
                    $me.Under.Visibility = 'Visible'
                }
                if ($null -ne $me.Under) { $me.Under.UpdateLayout() }
                if ($durata -gt 0) {
                    $ease = New-Object System.Windows.Media.Animation.CubicEase
                    $ease.EasingMode = 'EaseOut'
                    # A bare window has no veil and no page under the screen, so
                    # both of these are absent there and only the screen's own
                    # fade is left. They are guarded one at a time, because a
                    # throw here would carry off the FadeOut below with it and
                    # the screen would never leave at all.
                    if ($null -ne $me.Blur -and -not $me.Empty) {
                        if ($lunga) {
                            # The page comes into focus on the curve the Qt
                            # half's page does (layout.css): from a twentieth of
                            # the movement to nine tenths, falling quickly and
                            # settling slowly, because text is unreadable until
                            # the blur is under a pixel and a radius falling in
                            # a straight line reads as a smear that snaps sharp
                            # at the end. Half uncovered, the page is still
                            # plainly out of focus; uncovered, it is nearly
                            # there, and it settles into focus in plain sight.
                            $torna = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
                            $torna.BeginTime = [TimeSpan]::FromMilliseconds($durata * 0.05)
                            $fine = New-Object System.Windows.Media.Animation.SplineDoubleKeyFrame
                            $fine.Value = 0
                            $fine.KeyTime = [System.Windows.Media.Animation.KeyTime]::FromTimeSpan(
                                [TimeSpan]::FromMilliseconds($durata * 0.85))
                            $fine.KeySpline = New-Object System.Windows.Media.Animation.KeySpline(0.33, 0.4, 0.5, 1.0)
                            [void]$torna.KeyFrames.Add($fine)
                        } else {
                            $torna = New-Object System.Windows.Media.Animation.DoubleAnimation(
                                $me.BlurMax, 0, [TimeSpan]::FromMilliseconds($durata))
                            $torna.EasingFunction = $ease
                        }
                        $me.Blur.BeginAnimation(
                            [System.Windows.Media.Effects.BlurEffect]::RadiusProperty, $torna)
                    }
                    # The strip under the band goes over from the empty window
                    # to the bar's own colour while the empty window thins out,
                    # between a tenth and six tenths of the movement.
                    if ($null -ne $me.Strip) {
                        try {
                            $verso = $me.Strip.Was
                            if ($verso -is [System.Windows.Media.SolidColorBrush]) {
                                $passa = New-Object System.Windows.Media.Animation.ColorAnimation(
                                    $verso.Color, [TimeSpan]::FromMilliseconds($durata * 0.5))
                                $passa.BeginTime = [TimeSpan]::FromMilliseconds($durata * 0.1)
                                $passa.EasingFunction = New-Object SlantSmoothEase
                                $me.Strip.Brush.BeginAnimation(
                                    [System.Windows.Media.SolidColorBrush]::ColorProperty, $passa)
                            }
                        } catch { }
                    }
                    # The page does not move while it is uncovered. It used to
                    # come in from half a per cent larger and settle, and that
                    # made the whole window dirty on every frame: the page was
                    # redrawn on the render thread the splash shares, and on a
                    # 4K screen the fade went to 36-39 frames a second with
                    # holes up to 183 ms. Without it, measured on the screen:
                    # 3 holes, none longer than one frame.
                }
                $me.Core.FadeOut([Math]::Max(1, $durata), [Action] {
                    try {
                        [void]$me.Shell.Children.Remove($me.Element)
                        if ($null -ne $me.Under) { $me.Under.Effect = $null; $me.Under.CacheMode = $null }
                    } catch { }
                    # and the bar gets its own brush back, the one the band
                    # was built with, not a copy that happens to match it
                    try {
                        if ($null -ne $me.Strip) {
                            $me.Strip.Bar.Background = $me.Strip.Was
                            if ($null -ne $me.Chrome) { $me.Chrome.HeldStrip = $null; $me.Chrome.PaintStripSoon() }
                        }
                    } catch { }
                })
            } catch { }
        }.GetNewClosure()
        if ($durata -le 0) { & $parti; return }
        # A brand that moves comes home first (Settle, on the drawing thread),
        # and the fade starts when it is there: a mark that fades while its
        # parts are still apart looks like it was dropped. The wait is a
        # DispatcherTimer, whose priority is Background, the same one the
        # handover below is queued at, and whose tick is an event and so runs
        # whatever the runspace is doing.
        $casa = 0
        try { $casa = [int]$this.Core.Settle() } catch { $casa = 0 }
        if ($casa -gt 0) {
            $attesa = New-Object System.Windows.Threading.DispatcherTimer
            $attesa.Interval = [TimeSpan]::FromMilliseconds($casa)
            $attesa.add_Tick({
                param($src, $e)
                try { $src.Stop() } catch { }
                & $parti
            }.GetNewClosure())
            $attesa.Start()
            return
        }
        # Background, which is smoothed out after layout and after drawing:
        # the last step of a load usually leaves work queued, and those few
        # frames are the ones this transition needs. Not ApplicationIdle,
        # which a window with timers on it can keep waiting for.
        try {
            $this.Shell.Dispatcher.BeginInvoke(
                [System.Windows.Threading.DispatcherPriority]::Background, [action]$parti) | Out-Null
        } catch { & $parti }
    }

    return $splash
}

Export-ModuleMember -Function Get-SlantDataPath, Get-SlantTokens, Get-SlantPaletteNames,
    Get-SlantPalette, Get-SlantColor, Get-SlantMetric, Get-SlantBandRole, ConvertTo-SlantColorRef,
    New-SlantBrush, Get-SlantBrushes,
    Get-SlantBandPoints, Get-SlantRoundedPolyPath, Get-SlantBandPath, Get-SlantBandGeometry,
    Format-SlantCoord,
    Initialize-SlantChrome, Get-SlantCreditText, Set-SlantWindowFrame, Set-SlantWindowScheme,
    Set-SlantWindowTransitions, Set-SlantWindowClear, Test-SlantWindowZoomed, Get-SlantWindowStyle,
    Get-SlantWindowSizes, Get-SlantWindowHandle, Get-SlantWorkArea,
    New-SlantWindowButton, New-SlantTitleBar, Set-SlantLogo, Install-SlantWindow, Get-SlantFillUnder,
    New-SlantBrandButton, Set-SlantBrandAction,
    New-SlantVectorImage, Get-SlantArtSource, ConvertTo-SlantSvgTransform,
    Get-SlantWidgetColours, Set-SlantLogger, Write-SlantNote,
    Get-SlantHoverColor, Find-SlantHoverTarget, New-SlantHoverStoryboard,
    Get-SlantBaseBrushColor, Add-SlantHover, Set-SlantBorderColor, Test-SlantVisualAncestor,
    New-SlantDisc, Get-SlantDiscSource, New-SlantPicker,
    New-SlantArcGeometry, Show-SlantSplash, Initialize-SlantSplash
