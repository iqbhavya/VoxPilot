param(
    [string]$ServerUrl = "http://127.0.0.1:3847"
)

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

$winHCode = @"
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class VoiceTypingKey {
    [DllImport("user32.dll")]
    public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("user32.dll")]
    public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll")]
    public static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [DllImport("user32.dll")]
    public static extern void SwitchToThisWindow(IntPtr hWnd, bool fAltTab);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    public const uint MOD_ALT = 0x0001;
    public const uint MOD_CONTROL = 0x0002;
    public const uint MOD_NOREPEAT = 0x4000;
    public const uint VK_S = 0x53;

    public static void TriggerWinH() {
        const byte VK_LWIN = 0x5B;
        const byte VK_H = 0x48;
        const uint KEYUP = 0x0002;
        keybd_event(VK_LWIN, 0, 0, UIntPtr.Zero);
        keybd_event(VK_H, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(40);
        keybd_event(VK_H, 0, KEYUP, UIntPtr.Zero);
        keybd_event(VK_LWIN, 0, KEYUP, UIntPtr.Zero);
    }
}

public class HotkeyWindow : NativeWindow {
    public event Action HotkeyPressed;
    private const int WM_HOTKEY = 0x0312;

    protected override void WndProc(ref Message m) {
        if (m.Msg == WM_HOTKEY && m.WParam.ToInt32() == 9001) {
            if (HotkeyPressed != null) HotkeyPressed();
        }
        base.WndProc(ref m);
    }
}
"@
if (-not ("HotkeyWindow" -as [type])) {
    Add-Type -TypeDefinition $winHCode -Language CSharp -ReferencedAssemblies System.Windows.Forms
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Suzy"
        Width="780"
        SizeToContent="Height"
        WindowStyle="None"
        AllowsTransparency="True"
        Background="Transparent"
        Topmost="True"
        ShowInTaskbar="True"
        ResizeMode="NoResize"
        WindowStartupLocation="Manual">
    <Window.Resources>
        <Style x:Key="PillButton" TargetType="Button">
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="btnBorder"
                                Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="14"
                                Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="btnBorder" Property="Opacity" Value="0.88"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="btnBorder" Property="Opacity" Value="0.72"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Border CornerRadius="24"
            Background="#F2171426"
            BorderThickness="1.5"
            Padding="14,11"
            Margin="6">
        <Border.BorderBrush>
            <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                <GradientStop Color="#88A855F7" Offset="0"/>
                <GradientStop Color="#88EC4899" Offset="1"/>
            </LinearGradientBrush>
        </Border.BorderBrush>
        <Border.Effect>
            <DropShadowEffect BlurRadius="22" ShadowDepth="4" Opacity="0.55" Color="#1E1035"/>
        </Border.Effect>

        <Grid>
            <Grid.RowDefinitions>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>

            <!-- Top Row: Cute Suzy Badge + Input + Pill Buttons -->
            <Grid Grid.Row="0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>

                <!-- Cute Avatar / Drag Handle -->
                <Border Grid.Column="0"
                        Name="DragHandle"
                        Width="34"
                        Height="34"
                        CornerRadius="17"
                        Margin="0,0,10,0"
                        Cursor="SizeAll"
                        ToolTip="Suzy (drag to move)">
                    <Border.Background>
                        <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                            <GradientStop Color="#EC4899" Offset="0"/>
                            <GradientStop Color="#8B5CF6" Offset="1"/>
                        </LinearGradientBrush>
                    </Border.Background>
                    <TextBlock Text="✿"
                               Foreground="#FFFFFF"
                               FontSize="16"
                               HorizontalAlignment="Center"
                               VerticalAlignment="Center"/>
                </Border>

                <!-- Rounded Input Pill -->
                <Border Grid.Column="1"
                        Background="#231F3A"
                        BorderBrush="#44A855F7"
                        BorderThickness="1"
                        CornerRadius="14"
                        Padding="10,4">
                    <TextBox Name="CommandBox"
                             AutomationProperties.Name="Suzy"
                             Background="Transparent"
                             Foreground="#F9FAFB"
                             CaretBrush="#F472B6"
                             BorderThickness="0"
                             FontSize="14"
                             VerticalContentAlignment="Center"
                             ToolTip="Say 'Suzy', press Ctrl+Alt+S, or type here"/>
                </Border>

                <Button Grid.Column="2"
                        Name="MicBtn"
                        Style="{StaticResource PillButton}"
                        Content="Mic"
                        Width="62"
                        Height="34"
                        Margin="8,0,0,0"
                        Background="#2D264A"
                        Foreground="#E9D5FF"
                        BorderBrush="#55A855F7"
                        BorderThickness="1"
                        FontSize="13"
                        FontWeight="SemiBold"
                        Cursor="Hand"
                        ToolTip="Focus Suzy &amp; start Win+H Voice Typing"/>

                <Button Grid.Column="3"
                        Name="VoiceBtn"
                        Style="{StaticResource PillButton}"
                        Content="Voice"
                        Width="62"
                        Height="34"
                        Margin="8,0,0,0"
                        Background="#2D264A"
                        Foreground="#F9A8D4"
                        BorderBrush="#55EC4899"
                        BorderThickness="1"
                        FontSize="12.5"
                        FontWeight="SemiBold"
                        Cursor="Hand"
                        ToolTip="Toggle Suzy spoken voice replies"/>

                <Button Grid.Column="4"
                        Name="RunBtn"
                        Style="{StaticResource PillButton}"
                        Content="Run"
                        Width="72"
                        Height="34"
                        Margin="8,0,0,0"
                        Foreground="#FFFFFF"
                        BorderThickness="0"
                        FontSize="13"
                        FontWeight="SemiBold"
                        Cursor="Hand">
                    <Button.Background>
                        <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                            <GradientStop Color="#EC4899" Offset="0"/>
                            <GradientStop Color="#8B5CF6" Offset="1"/>
                        </LinearGradientBrush>
                    </Button.Background>
                </Button>

                <Button Grid.Column="5"
                        Name="CloseBtn"
                        Style="{StaticResource PillButton}"
                        Content="×"
                        Width="32"
                        Height="32"
                        Margin="8,0,0,0"
                        Background="#241F3A"
                        Foreground="#C4B5FD"
                        BorderThickness="0"
                        FontSize="15"
                        FontWeight="Bold"
                        Cursor="Hand"
                        ToolTip="Close Suzy"/>
            </Grid>

            <!-- Expandable Cute Chat Reply Bubble -->
            <Border Grid.Row="1"
                    Name="ReplyBubble"
                    Visibility="Collapsed"
                    Background="#231E3B"
                    BorderBrush="#44EC4899"
                    BorderThickness="1"
                    CornerRadius="14"
                    Padding="12,8"
                    Margin="44,8,4,2">
                <TextBlock Name="ReplyText"
                           Text=""
                           Foreground="#F3E8FF"
                           FontSize="13"
                           TextWrapping="Wrap"/>
            </Border>

            <!-- Bottom Row: Status + Latency -->
            <Grid Grid.Row="2" Margin="44,6,4,0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <TextBlock Grid.Column="0"
                           Name="StatusText"
                           Text="Suzy is ready • Ctrl+Alt+S or say 'Hey Suzy'"
                           Foreground="#C4B5FD"
                           FontSize="11.5"
                           TextTrimming="CharacterEllipsis"/>
                <TextBlock Grid.Column="1"
                           Name="MetricsText"
                           Text="Local Ollama"
                           Foreground="#F9A8D4"
                           FontSize="11.5"
                           FontWeight="SemiBold"
                           Margin="12,0,0,0"/>
            </Grid>
        </Grid>
    </Border>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

# Position near bottom center of primary screen
$workArea = [System.Windows.SystemParameters]::WorkArea
$window.Left = ($workArea.Width - $window.Width) / 2 + $workArea.Left
$window.Top = $workArea.Bottom - 130

$dragHandle = $window.FindName("DragHandle")
$commandBox = $window.FindName("CommandBox")
$micBtn = $window.FindName("MicBtn")
$voiceBtn = $window.FindName("VoiceBtn")
$runBtn = $window.FindName("RunBtn")
$closeBtn = $window.FindName("CloseBtn")
$replyBubble = $window.FindName("ReplyBubble")
$replyText = $window.FindName("ReplyText")
$statusText = $window.FindName("StatusText")
$metricsText = $window.FindName("MetricsText")

$script:isRunning = $false

$dragHandle.Add_MouseLeftButtonDown({
    $window.DragMove()
})

$closeBtn.Add_Click({
    $window.Close()
})

function Invoke-ApiAsync {
    param([string]$Method, [string]$Path, [string]$Body = $null, [int]$TimeoutMs = 60000)
    $req = [System.Net.HttpWebRequest]::Create("$ServerUrl$Path")
    $req.Method = $Method
    $req.ContentType = "application/json"
    $req.Timeout = $TimeoutMs
    if ($Body) {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
        $req.ContentLength = $bytes.Length
        $stream = $req.GetRequestStream()
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Close()
    }
    $resp = $req.GetResponse()
    $sr = New-Object System.IO.StreamReader($resp.GetResponseStream())
    $text = $sr.ReadToEnd()
    $sr.Close()
    $resp.Close()
    return ($text | ConvertFrom-Json)
}

# Poll server status every 350ms for live step updates
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(350)
$timer.Add_Tick({
    try {
        $st = Invoke-ApiAsync -Method "GET" -Path "/status" -TimeoutMs 800
        if ($st.status) {
            $statusText.Text = $st.status
        }
        if ($st.metrics) {
            $metricsText.Text = $st.metrics
        }
        if ($st.reply -and -not [string]::IsNullOrWhiteSpace([string]$st.reply)) {
            $replyText.Text = "✿ Suzy: $($st.reply)"
            $replyBubble.Visibility = [System.Windows.Visibility]::Visible
        } else {
            $replyBubble.Visibility = [System.Windows.Visibility]::Collapsed
        }
        if ($null -ne $st.voiceEnabled) {
            if ([bool]$st.voiceEnabled) {
                $voiceBtn.Content = "Voice"
                $voiceBtn.Opacity = 1.0
            } else {
                $voiceBtn.Content = "Muted"
                $voiceBtn.Opacity = 0.55
            }
        }
        $script:isRunning = [bool]$st.running
        if ($script:isRunning) {
            $runBtn.Content = "Stop"
            $runBtn.Background = [System.Windows.Media.Brushes]::Crimson
        } else {
            $runBtn.Content = "Run"
            $runBtn.Background = (New-Object System.Windows.Media.BrushConverter).ConvertFromString("#EC4899")
        }
    } catch {
        $statusText.Text = "Waiting for local server ($ServerUrl)..."
    }
})
$timer.Start()

function Submit-Command {
    $cmd = $commandBox.Text.Trim()
    # Strip trailing voice trigger phrases if Win+H typed them into the box
    $cmd = ($cmd -replace '(?i)[\s,]*\b(run\s+su[sz][iey]+|su[sz][iey]+\s+run)\b[.!?,\s]*$', '').Trim()
    if ([string]::IsNullOrWhiteSpace($cmd)) { return }
    $commandBox.Text = $cmd
    $statusText.Text = "Planning with Ollama..."
    $payload = @{ command = $cmd } | ConvertTo-Json -Compress
    try {
        Invoke-ApiAsync -Method "POST" -Path "/run" -Body $payload -TimeoutMs 2000 | Out-Null
    } catch {
        $statusText.Text = "Error: $($_.Exception.Message)"
    }
}

$commandBox.Add_TextChanged({
    if ($script:isRunning) { return }
    if ($commandBox.Text -match '(?i)\b(run\s+su[sz][iey]+|su[sz][iey]+\s+run)\b[.!?,\s]*$') {
        Submit-Command
    }
})

$runBtn.Add_Click({
    if ($script:isRunning) {
        try { Invoke-ApiAsync -Method "POST" -Path "/stop" -Body "{}" -TimeoutMs 1000 | Out-Null } catch {}
        return
    }
    Submit-Command
})

$commandBox.Add_KeyDown({
    param($sender, $e)
    if ($e.Key -eq [System.Windows.Input.Key]::Return -and -not $script:isRunning) {
        Submit-Command
        $e.Handled = $true
    }
})

function Start-VoiceTypingInBox {
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper $window).Handle
    [VoiceTypingKey]::SwitchToThisWindow($hwnd, $true)
    [VoiceTypingKey]::SetForegroundWindow($hwnd) | Out-Null
    $window.Activate() | Out-Null
    [System.Windows.Input.Keyboard]::Focus($commandBox) | Out-Null
    $commandBox.Focus() | Out-Null
    $commandBox.SelectAll()
    Start-Sleep -Milliseconds 60
    [VoiceTypingKey]::TriggerWinH()
    $statusText.Text = "Suzy focused (Win+H active) - speak or type, then say 'Run Suzy' or press Enter"
}

$micBtn.Add_Click({
    Start-VoiceTypingInBox
})

$voiceBtn.Add_Click({
    try {
        Invoke-ApiAsync -Method "POST" -Path "/voice" -Body "{}" -TimeoutMs 1500 | Out-Null
    } catch {}
})

# Lightweight wake-word listener ("Suzy" / "Hey Suzy" to focus, "Suzy run" to execute)
$script:wakeRecognizer = $null
try {
    Add-Type -AssemblyName System.Speech
    $wakeEngine = New-Object System.Speech.Recognition.SpeechRecognitionEngine
    $choices = New-Object System.Speech.Recognition.Choices
    $wakePhrases = @("Suzy", "Hey Suzy", "Susie", "Hey Susie", "Suzie", "Hey Suzie")
    $runPhrases  = @("Suzy run", "Run Suzy", "Susie run", "Run Susie", "Suzie run", "Run Suzie", "Run it")
    $choices.Add([string[]]($wakePhrases + $runPhrases))
    $gb = New-Object System.Speech.Recognition.GrammarBuilder
    $gb.Append($choices)
    $wakeEngine.LoadGrammar((New-Object System.Speech.Recognition.Grammar $gb))
    $wakeEngine.SetInputToDefaultAudioDevice()

    $wakeEngine.Add_SpeechRecognized({
        param($s, $e)
        if ($e.Result.Confidence -lt 0.70) { return }
        $phrase = $e.Result.Text
        $window.Dispatcher.Invoke([Action]{
            if ($runPhrases -contains $phrase) {
                Submit-Command
            } else {
                Start-VoiceTypingInBox
            }
        })
    })
    $wakeEngine.RecognizeAsync([System.Speech.Recognition.RecognizeMode]::Multiple)
    $script:wakeRecognizer = $wakeEngine
} catch {
    $statusText.Text = "Wake-word unavailable (use 'Click Suzy' with Voice Access)"
}

$script:hotkeySink = $null
$window.Add_SourceInitialized({
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper $window).Handle
    $sink = New-Object HotkeyWindow
    $sink.AssignHandle($hwnd)
    $sink.add_HotkeyPressed({
        $window.Dispatcher.Invoke([Action]{
            Start-VoiceTypingInBox
        })
    })
    $script:hotkeySink = $sink
    $ok = [VoiceTypingKey]::RegisterHotKey($hwnd, 9001, ([VoiceTypingKey]::MOD_CONTROL -bor [VoiceTypingKey]::MOD_ALT -bor [VoiceTypingKey]::MOD_NOREPEAT), [VoiceTypingKey]::VK_S)
    if (-not $ok) {
        $statusText.Text = "Note: Ctrl+Alt+S is in use by another shortcut/app"
    }
})

$window.Add_Closed({
    $timer.Stop()
    try {
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper $window).Handle
        [VoiceTypingKey]::UnregisterHotKey($hwnd, 9001) | Out-Null
        if ($script:hotkeySink) { $script:hotkeySink.ReleaseHandle() }
    } catch {}
    if ($script:wakeRecognizer) {
        try {
            $script:wakeRecognizer.RecognizeAsyncStop()
            $script:wakeRecognizer.Dispose()
        } catch {}
    }
})

$window.ShowDialog() | Out-Null
