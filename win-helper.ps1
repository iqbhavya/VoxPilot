param(
    [Parameter(Mandatory = $true)]
    [string]$Action,
    [string]$Payload = "{}"
)

$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

$win32Code = @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public class Win32Helper {
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int count);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool BringWindowToTop(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool SetCursorPos(int X, int Y);

    [DllImport("user32.dll")]
    public static extern void mouse_event(uint dwFlags, int dx, int dy, uint dwData, UIntPtr dwExtraInfo);

    [DllImport("user32.dll")]
    public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    public const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    public const uint MOUSEEVENTF_LEFTUP = 0x0004;
    public const uint MOUSEEVENTF_RIGHTDOWN = 0x0008;
    public const uint MOUSEEVENTF_RIGHTUP = 0x0010;
    public const uint MOUSEEVENTF_WHEEL = 0x0800;
    public const uint KEYEVENTF_KEYUP = 0x0002;
    public const int SW_RESTORE = 9;
    public const int SW_MINIMIZE = 6;
    public const int SW_MAXIMIZE = 3;

    [DllImport("user32.dll")]
    public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
    public const uint WM_CLOSE = 0x0010;

    public static void Scroll(int delta) {
        mouse_event(MOUSEEVENTF_WHEEL, 0, 0, (uint)delta, UIntPtr.Zero);
    }

    public static void LeftClick(int x, int y) {
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(40);
        mouse_event(MOUSEEVENTF_LEFTDOWN, x, y, 0, UIntPtr.Zero);
        mouse_event(MOUSEEVENTF_LEFTUP, x, y, 0, UIntPtr.Zero);
    }

    public static void DoubleClick(int x, int y) {
        LeftClick(x, y);
        System.Threading.Thread.Sleep(60);
        LeftClick(x, y);
    }

    public static void RightClick(int x, int y) {
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(40);
        mouse_event(MOUSEEVENTF_RIGHTDOWN, x, y, 0, UIntPtr.Zero);
        mouse_event(MOUSEEVENTF_RIGHTUP, x, y, 0, UIntPtr.Zero);
    }
}
"@

if (-not ("Win32Helper" -as [type])) {
    Add-Type -TypeDefinition $win32Code -Language CSharp
}

function Write-JsonResult {
    param([bool]$Ok, [string]$Message, $Data = $null)
    $obj = @{ ok = $Ok; message = $Message; data = $Data }
    $obj | ConvertTo-Json -Compress -Depth 5
}

function Escape-SendKeys {
    param([string]$Text)
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $Text.ToCharArray()) {
        switch ($ch) {
            '+' { [void]$sb.Append('{+}') }
            '^' { [void]$sb.Append('{^}') }
            '%' { [void]$sb.Append('{%}') }
            '~' { [void]$sb.Append('{~}') }
            '(' { [void]$sb.Append('{(}') }
            ')' { [void]$sb.Append('{)}') }
            '{' { [void]$sb.Append('{{}') }
            '}' { [void]$sb.Append('{}}') }
            '[' { [void]$sb.Append('{[}') }
            ']' { [void]$sb.Append('{]}') }
            "`r" { }
            "`n" { [void]$sb.Append('{ENTER}') }
            "`t" { [void]$sb.Append('{TAB}') }
            default { [void]$sb.Append($ch) }
        }
    }
    return $sb.ToString()
}

function Convert-KeysToSendKeys {
    param([string[]]$Keys)
    $mods = ""
    $main = ""
    foreach ($k in $Keys) {
        $kl = $k.ToLower().Trim()
        switch ($kl) {
            "ctrl" { $mods += "^" }
            "control" { $mods += "^" }
            "alt" { $mods += "%" }
            "shift" { $mods += "+" }
            "enter" { $main = "{ENTER}" }
            "return" { $main = "{ENTER}" }
            "tab" { $main = "{TAB}" }
            "esc" { $main = "{ESC}" }
            "escape" { $main = "{ESC}" }
            "space" { $main = " " }
            "backspace" { $main = "{BACKSPACE}" }
            "delete" { $main = "{DELETE}" }
            "del" { $main = "{DELETE}" }
            "up" { $main = "{UP}" }
            "down" { $main = "{DOWN}" }
            "left" { $main = "{LEFT}" }
            "right" { $main = "{RIGHT}" }
            "home" { $main = "{HOME}" }
            "end" { $main = "{END}" }
            "pgup" { $main = "{PGUP}" }
            "pgdn" { $main = "{PGDN}" }
            default {
                if ($kl -match '^f(\d{1,2})$') {
                    $main = "{F$($Matches[1])}"
                } elseif ($kl.Length -eq 1) {
                    $main = Escape-SendKeys -Text $kl
                } else {
                    $main = "{$($kl.ToUpper())}"
                }
            }
        }
    }
    return "$mods$main"
}

$data = $Payload | ConvertFrom-Json

switch ($Action) {
    "open_app" {
        $target = [string]$data.target
        if ([string]::IsNullOrWhiteSpace($target)) {
            Write-JsonResult $false "Missing target app name"
            exit 0
        }
        try {
            Start-Process -FilePath $target -ErrorAction Stop | Out-Null
            Write-JsonResult $true "Launched $target"
        } catch {
            # Fallback: search Start Menu apps via Get-StartApps
            $apps = Get-StartApps | Where-Object { $_.Name -like "*$target*" } | Select-Object -First 1
            if ($apps) {
                Start-Process "shell:AppsFolder\$($apps.AppID)"
                Write-JsonResult $true "Launched $($apps.Name)"
            } else {
                Write-JsonResult $false "Could not find or launch '$target'"
            }
        }
    }

    "focus_app" {
        $query = ([string]$data.target).Trim()
        $queryNoSpace = ($query -replace '\s+', '').ToLower()
        $procs = Get-Process | Where-Object {
            if ($_.MainWindowHandle -eq 0 -or $_.MainWindowTitle -in @("Voice Companion", "Suzy")) { return $false }
            $pName = ($_.ProcessName -replace '\s+', '').ToLower()
            $wTitle = ($_.MainWindowTitle -replace '\s+', '').ToLower()
            $_.ProcessName -like "*$query*" -or $_.MainWindowTitle -like "*$query*" -or
            ($queryNoSpace.Length -ge 3 -and ($pName -like "*$queryNoSpace*" -or $wTitle -like "*$queryNoSpace*"))
        } | Select-Object -First 1
        if ($procs) {
            [Win32Helper]::ShowWindow($procs.MainWindowHandle, [Win32Helper]::SW_RESTORE) | Out-Null
            [Win32Helper]::BringWindowToTop($procs.MainWindowHandle) | Out-Null
            [Win32Helper]::SetForegroundWindow($procs.MainWindowHandle) | Out-Null
            Write-JsonResult $true "Focused $($procs.MainWindowTitle)"
        } else {
            Write-JsonResult $false "No open window matching '$query'"
        }
    }

    "type_text" {
        $text = [string]$data.text
        $pressEnter = [bool]$data.pressEnter
        if ($text.Length -gt 0) {
            $escaped = Escape-SendKeys -Text $text
            [System.Windows.Forms.SendKeys]::SendWait($escaped)
        }
        if ($pressEnter) {
            Start-Sleep -Milliseconds 60
            [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
        }
        Write-JsonResult $true "Typed text"
    }

    "hotkey" {
        $keys = @($data.keys)
        if ($keys.Count -eq 1 -and ($keys[0].ToLower() -eq "win" -or $keys[0].ToLower() -eq "windows")) {
            [Win32Helper]::keybd_event(0x5B, 0, 0, [UIntPtr]::Zero)
            Start-Sleep -Milliseconds 40
            [Win32Helper]::keybd_event(0x5B, 0, [Win32Helper]::KEYEVENTF_KEYUP, [UIntPtr]::Zero)
            Write-JsonResult $true "Pressed Windows key"
            exit 0
        }
        $seq = Convert-KeysToSendKeys -Keys $keys
        [System.Windows.Forms.SendKeys]::SendWait($seq)
        Write-JsonResult $true "Sent hotkey $($keys -join '+')"
    }

    "click_ui" {
        $target = ([string]$data.target).Trim()
        if ([string]::IsNullOrWhiteSpace($target)) {
            Write-JsonResult $false "Missing UI element target name"
            exit 0
        }
        $hwnd = [Win32Helper]::GetForegroundWindow()
        if ($hwnd -eq [IntPtr]::Zero) {
            Write-JsonResult $false "No foreground window"
            exit 0
        }
        $root = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
        $cond = [System.Windows.Automation.Condition]::TrueCondition
        $elements = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)

        $best = $null
        $exactMatch = $null
        foreach ($el in $elements) {
            try {
                if ($el.Current.IsOffscreen) { continue }
                $name = [string]$el.Current.Name
                if ([string]::IsNullOrWhiteSpace($name)) { continue }
                $rect = $el.Current.BoundingRectangle
                if ($rect.IsEmpty -or $rect.Width -le 0 -or $rect.Height -le 0) { continue }
                if ($name.Equals($target, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $exactMatch = $el
                    break
                }
                if ($null -eq $best -and $name.IndexOf($target, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    $best = $el
                }
            } catch { }
        }

        $chosen = if ($exactMatch) { $exactMatch } else { $best }
        if ($null -eq $chosen) {
            Write-JsonResult $false "UI element '$target' not found in active window"
            exit 0
        }

        $r = $chosen.Current.BoundingRectangle
        $cx = [int]($r.X + ($r.Width / 2))
        $cy = [int]($r.Y + ($r.Height / 2))
        $btn = if ($data.button) { ([string]$data.button).ToLower() } else { "left" }
        switch ($btn) {
            "double" { [Win32Helper]::DoubleClick($cx, $cy) }
            "right" { [Win32Helper]::RightClick($cx, $cy) }
            default { [Win32Helper]::LeftClick($cx, $cy) }
        }
        Write-JsonResult $true "Clicked '$($chosen.Current.Name)' at ($cx, $cy)" @{ x = $cx; y = $cy; name = $chosen.Current.Name }
    }

    "list_ui" {
        $hwnd = [Win32Helper]::GetForegroundWindow()
        if ($hwnd -eq [IntPtr]::Zero) {
            Write-JsonResult $false "No foreground window"
            exit 0
        }
        $root = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
        $elements = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
        $items = New-Object System.Collections.Generic.List[string]
        foreach ($el in $elements) {
            try {
                if ($el.Current.IsOffscreen) { continue }
                $name = ([string]$el.Current.Name).Trim()
                if ([string]::IsNullOrWhiteSpace($name)) { continue }
                $ct = $el.Current.ControlType.ProgrammaticName -replace '^ControlType\.', ''
                if ($ct -in @("Button", "MenuItem", "TabItem", "Hyperlink", "CheckBox", "RadioButton", "ComboBox", "Edit", "ListItem")) {
                    $label = "$ct`: $name"
                    if (-not $items.Contains($label)) {
                        $items.Add($label)
                    }
                    if ($items.Count -ge 40) { break }
                }
            } catch { }
        }
        Write-JsonResult $true "Listed UI elements" $items
    }

    "click_xy" {
        $x = [int]$data.x
        $y = [int]$data.y
        $normalized = [bool]$data.normalized
        if ($normalized) {
            $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
            $x = [int](($x / 1000.0) * $bounds.Width)
            $y = [int](($y / 1000.0) * $bounds.Height)
        }
        $btn = if ($data.button) { ([string]$data.button).ToLower() } else { "left" }
        switch ($btn) {
            "double" { [Win32Helper]::DoubleClick($x, $y) }
            "right" { [Win32Helper]::RightClick($x, $y) }
            default { [Win32Helper]::LeftClick($x, $y) }
        }
        Write-JsonResult $true "Clicked ($x, $y)" @{ x = $x; y = $y }
    }

    "screenshot" {
        $outPath = [string]$data.path
        if ([string]::IsNullOrWhiteSpace($outPath)) {
            $outPath = Join-Path $env:TEMP "voice_companion_screen.png"
        }
        $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $bmp = New-Object System.Drawing.Bitmap($bounds.Width, $bounds.Height)
        $gfx = [System.Drawing.Graphics]::FromImage($bmp)
        $gfx.CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
        $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $gfx.Dispose()
        $bmp.Dispose()
        Write-JsonResult $true "Saved screenshot" @{ path = $outPath; width = $bounds.Width; height = $bounds.Height }
    }

    "active_window" {
        $hwnd = [Win32Helper]::GetForegroundWindow()
        $sb = New-Object System.Text.StringBuilder 512
        [Win32Helper]::GetWindowText($hwnd, $sb, 512) | Out-Null
        Write-JsonResult $true "Active window" @{ title = $sb.ToString() }
    }

    "list_windows" {
        $wins = Get-Process | Where-Object {
            $_.MainWindowHandle -ne 0 -and
            -not [string]::IsNullOrWhiteSpace($_.MainWindowTitle) -and
            $_.MainWindowTitle -notin @("Voice Companion", "Suzy")
        } | ForEach-Object {
            "$($_.ProcessName): $($_.MainWindowTitle)"
        } | Select-Object -Unique -First 15
        Write-JsonResult $true "Open windows" @($wins)
    }

    "click_input" {
        $hint = ([string]$data.target).Trim()
        $hwnd = [Win32Helper]::GetForegroundWindow()
        if ($hwnd -eq [IntPtr]::Zero) {
            Write-JsonResult $false "No foreground window"
            exit 0
        }
        $root = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
        $cond = New-Object System.Windows.Automation.OrCondition(
            (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Edit)),
            (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Document))
        )
        $elements = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)

        $chosen = $null
        $bestScore = -1
        foreach ($el in $elements) {
            try {
                if ($el.Current.IsOffscreen -or -not $el.Current.IsEnabled) { continue }
                $r = $el.Current.BoundingRectangle
                if ($r.IsEmpty -or $r.Width -lt 20 -or $r.Height -lt 10) { continue }
                $name = [string]$el.Current.Name
                $score = [int]$r.Y
                if (-not [string]::IsNullOrWhiteSpace($hint) -and $name.IndexOf($hint, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    $score += 10000
                }
                if ($score -gt $bestScore) {
                    $bestScore = $score
                    $chosen = $el
                }
            } catch { }
        }

        if ($null -eq $chosen) {
            Write-JsonResult $false "No text input box found in active window"
            exit 0
        }

        $cr = $chosen.Current.BoundingRectangle
        $cx = [int]($cr.X + ($cr.Width / 2))
        $cy = [int]($cr.Y + ($cr.Height / 2))
        [Win32Helper]::LeftClick($cx, $cy)
        Write-JsonResult $true "Clicked input box '$($chosen.Current.Name)' at ($cx, $cy)" @{ x = $cx; y = $cy }
    }

    "scroll" {
        $dir = ([string]$data.direction).ToLower().Trim()
        $amount = if ($data.amount) { [int]$data.amount } else { 3 }
        $delta = 120 * $amount
        if ($dir -eq "down") { $delta = -$delta }
        [Win32Helper]::Scroll($delta)
        Write-JsonResult $true "Scrolled $dir"
    }

    "window_action" {
        $op = ([string]$data.op).ToLower().Trim()
        $hwnd = [Win32Helper]::GetForegroundWindow()
        if ($hwnd -eq [IntPtr]::Zero) {
            Write-JsonResult $false "No foreground window"
            exit 0
        }
        switch ($op) {
            "minimize" { [Win32Helper]::ShowWindow($hwnd, [Win32Helper]::SW_MINIMIZE) | Out-Null }
            "maximize" { [Win32Helper]::ShowWindow($hwnd, [Win32Helper]::SW_MAXIMIZE) | Out-Null }
            "restore"  { [Win32Helper]::ShowWindow($hwnd, [Win32Helper]::SW_RESTORE) | Out-Null }
            "close"    { [Win32Helper]::PostMessage($hwnd, [Win32Helper]::WM_CLOSE, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
            default    { Write-JsonResult $false "Unknown window_action: $op"; exit 0 }
        }
        Write-JsonResult $true "Window $op"
    }

    "speak" {
        $text = ([string]$data.text).Trim()
        if ([string]::IsNullOrWhiteSpace($text)) {
            Write-JsonResult $false "Nothing to speak"
            exit 0
        }
        Add-Type -AssemblyName System.Speech
        $synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
        try {
            $zira = $synth.GetInstalledVoices() | Where-Object { $_.Enabled -and $_.VoiceInfo.Name -like "*Zira*" } | Select-Object -First 1
            if ($zira) { $synth.SelectVoice($zira.VoiceInfo.Name) }
            $synth.Rate = 1
            $synth.Speak($text)
            Write-JsonResult $true "Spoke reply"
        } finally {
            $synth.Dispose()
        }
    }

    "listen_once" {
        Add-Type -AssemblyName System.Speech
        $recognizer = New-Object System.Speech.Recognition.SpeechRecognitionEngine
        $recognizer.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
        $recognizer.SetInputToDefaultAudioDevice()
        $result = $recognizer.Recognize([TimeSpan]::FromSeconds(8))
        $recognizer.Dispose()
        if ($result -and -not [string]::IsNullOrWhiteSpace($result.Text)) {
            Write-JsonResult $true "Recognized speech" @{ text = $result.Text }
        } else {
            Write-JsonResult $false "No speech detected"
        }
    }

    default {
        Write-JsonResult $false "Unknown action: $Action"
    }
}
