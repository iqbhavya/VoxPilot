param(
    [string]$ServerUrl = "http://localhost:3847"
)

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Voice Companion"
        Width="720"
        Height="96"
        WindowStyle="None"
        AllowsTransparency="True"
        Background="Transparent"
        Topmost="True"
        ShowInTaskbar="True"
        ResizeMode="NoResize"
        WindowStartupLocation="Manual">
    <Border CornerRadius="16"
            Background="#EE14171F"
            BorderBrush="#33FFFFFF"
            BorderThickness="1"
            Padding="14,10">
        <Border.Effect>
            <DropShadowEffect BlurRadius="20" ShadowDepth="4" Opacity="0.55" Color="#000000"/>
        </Border.Effect>
        <Grid>
            <Grid.RowDefinitions>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>

            <!-- Top Row: Drag handle + Input + Buttons -->
            <Grid Grid.Row="0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>

                <TextBlock Grid.Column="0"
                           Name="DragHandle"
                           Text="::"
                           Foreground="#6B7280"
                           FontSize="15"
                           FontWeight="Bold"
                           VerticalAlignment="Center"
                           Margin="2,0,10,0"
                           Cursor="SizeAll"
                           ToolTip="Drag to move"/>

                <TextBox Grid.Column="1"
                         Name="CommandBox"
                         Background="#1F2430"
                         Foreground="#F3F4F6"
                         CaretBrush="#60A5FA"
                         BorderBrush="#334155"
                         BorderThickness="1"
                         FontSize="14"
                         Padding="10,7"
                         VerticalContentAlignment="Center"
                         ToolTip="Type or dictate with Windows Voice Access"/>

                <Button Grid.Column="2"
                        Name="MicBtn"
                        Content="Mic"
                        Width="58"
                        Height="34"
                        Margin="8,0,0,0"
                        Background="#252B3B"
                        Foreground="#E5E7EB"
                        BorderBrush="#3B4254"
                        BorderThickness="1"
                        FontSize="13"
                        FontWeight="SemiBold"
                        Cursor="Hand"
                        ToolTip="Speak one command using offline Windows speech"/>

                <Button Grid.Column="3"
                        Name="RunBtn"
                        Content="Run"
                        Width="68"
                        Height="34"
                        Margin="8,0,0,0"
                        Background="#2563EB"
                        Foreground="#FFFFFF"
                        BorderThickness="0"
                        FontSize="13"
                        FontWeight="SemiBold"
                        Cursor="Hand"/>

                <Button Grid.Column="4"
                        Name="CloseBtn"
                        Content="X"
                        Width="30"
                        Height="34"
                        Margin="8,0,0,0"
                        Background="Transparent"
                        Foreground="#9CA3AF"
                        BorderThickness="0"
                        FontSize="13"
                        FontWeight="Bold"
                        Cursor="Hand"
                        ToolTip="Close companion"/>
            </Grid>

            <!-- Bottom Row: Status + Latency -->
            <Grid Grid.Row="1" Margin="24,6,4,0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <TextBlock Grid.Column="0"
                           Name="StatusText"
                           Text="Ready - dictate with Windows Voice Access or click Mic"
                           Foreground="#9CA3AF"
                           FontSize="11.5"
                           TextTrimming="CharacterEllipsis"/>
                <TextBlock Grid.Column="1"
                           Name="MetricsText"
                           Text="Local Ollama"
                           Foreground="#60A5FA"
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
$window.Top = $workArea.Bottom - $window.Height - 24

$dragHandle = $window.FindName("DragHandle")
$commandBox = $window.FindName("CommandBox")
$micBtn = $window.FindName("MicBtn")
$runBtn = $window.FindName("RunBtn")
$closeBtn = $window.FindName("CloseBtn")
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
    param([string]$Method, [string]$Path, [string]$Body = $null)
    $req = [System.Net.HttpWebRequest]::Create("$ServerUrl$Path")
    $req.Method = $Method
    $req.ContentType = "application/json"
    $req.Timeout = 60000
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
        $st = Invoke-ApiAsync -Method "GET" -Path "/status"
        if ($st.status) {
            $statusText.Text = $st.status
        }
        if ($st.metrics) {
            $metricsText.Text = $st.metrics
        }
        $script:isRunning = [bool]$st.running
        if ($script:isRunning) {
            $runBtn.Content = "Stop"
            $runBtn.Background = [System.Windows.Media.Brushes]::Crimson
        } else {
            $runBtn.Content = "Run"
            $runBtn.Background = (New-Object System.Windows.Media.BrushConverter).ConvertFromString("#2563EB")
        }
    } catch {
        $statusText.Text = "Waiting for local server ($ServerUrl)..."
    }
})
$timer.Start()

function Submit-Command {
    $cmd = $commandBox.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($cmd)) { return }
    $statusText.Text = "Planning with Ollama..."
    $payload = @{ command = $cmd } | ConvertTo-Json -Compress
    [System.Threading.Tasks.Task]::Run([Action]{
        try {
            Invoke-ApiAsync -Method "POST" -Path "/run" -Body $payload | Out-Null
        } catch {
            $window.Dispatcher.Invoke([Action]{
                $statusText.Text = "Error: $($_.Exception.Message)"
            })
        }
    }) | Out-Null
}

$runBtn.Add_Click({
    if ($script:isRunning) {
        try { Invoke-ApiAsync -Method "POST" -Path "/stop" -Body "{}" | Out-Null } catch {}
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

$micBtn.Add_Click({
    $micBtn.IsEnabled = $false
    $micBtn.Content = "..."
    $statusText.Text = "Listening (speak now)..."
    [System.Threading.Tasks.Task]::Run([Action]{
        try {
            $res = Invoke-ApiAsync -Method "POST" -Path "/listen" -Body "{}"
            $window.Dispatcher.Invoke([Action]{
                $micBtn.IsEnabled = $true
                $micBtn.Content = "Mic"
                if ($res.ok -and $res.text) {
                    $commandBox.Text = $res.text
                    Submit-Command
                } else {
                    $statusText.Text = if ($res.message) { $res.message } else { "No speech detected" }
                }
            })
        } catch {
            $window.Dispatcher.Invoke([Action]{
                $micBtn.IsEnabled = $true
                $micBtn.Content = "Mic"
                $statusText.Text = "Mic error: $($_.Exception.Message)"
            })
        }
    }) | Out-Null
})

$window.Add_Closed({
    $timer.Stop()
})

$window.ShowDialog() | Out-Null
