# Starts a local Zole server plus game windows, to try the online mode on one PC.
#
#   .\tools\run_local.ps1                    # server + your window + 2 bot players
#   .\tools\run_local.ps1 -Humans 3 -Bots 0  # server + 3 windows (play all seats yourself / with friends)
#
# To stop everything: Get-Process Godot* | Stop-Process
param(
    [int]$Humans = 1,
    [int]$Bots = 2,
    [string]$Godot = "$env:USERPROFILE\Godot\Godot_v4.7.2-stable_win64_console.exe",
    [int]$Port = 24680
)

$project = Split-Path -Parent $PSScriptRoot
$url = "ws://127.0.0.1:$Port"

Start-Process $Godot -ArgumentList @('--headless', '--path', "`"$project`"", 'res://scenes/server.tscn', '--', "--port=$Port")
Start-Sleep -Seconds 2

$botNames = @('Bot Brencis', 'Bot Liba', 'Bot Zikeris')
for ($i = 0; $i -lt $Bots; $i++) {
    Start-Process $Godot -ArgumentList @('--headless', '--path', "`"$project`"", 'res://scenes/bot_client.tscn', '--', "`"--name=$($botNames[$i])`"", "--server=$url")
}

$names = @('Janis', 'Player2', 'Player3')
for ($i = 0; $i -lt $Humans; $i++) {
    Start-Process $Godot -ArgumentList @('--path', "`"$project`"", '--resolution', '1280x720', 'res://scenes/online.tscn', '--', "--name=$($names[$i])", "--server=$url", '--autoconnect')
}
