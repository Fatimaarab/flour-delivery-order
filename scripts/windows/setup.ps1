$ErrorActionPreference = 'Stop'

function Invoke-Node {
    param([string[]]$Arguments, [int[]]$AllowedExitCodes = @(0))
    & $node @Arguments
    if ($LASTEXITCODE -notin $AllowedExitCodes) {
        throw "Node command failed with exit code ${LASTEXITCODE}: $($Arguments -join ' ')"
    }
}

function Protect-InstallDirectory {
    param([string]$Path)
    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in @('S-1-5-18', 'S-1-5-32-544')) {
        $identity = [System.Security.Principal.SecurityIdentifier]::new($sid)
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
            $identity, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
        $acl.AddAccessRule($rule)
    }
    $acl.SetOwner([System.Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))
    Set-Acl -LiteralPath $Path -AclObject $acl
}

$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error 'Right-click the installer and choose Run as administrator.'
}

$root = Join-Path $env:ProgramFiles 'ArdHavaleh'
$node = Join-Path $root 'runtime\node.exe'
$taskName = 'ArdHavaleh'
$firewallRule = 'ArdHavaleh-Production'
$lock = [System.Threading.Mutex]::new($false, 'Global\ArdHavalehSetup')
$locked = $false
$locationPushed = $false

try {
    try { $locked = $lock.WaitOne(0) }
    catch [System.Threading.AbandonedMutexException] { $locked = $true }
    if (-not $locked) { throw 'Another copy of the installer is running.' }

    $task = Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue
    if ($task -and ($task.Actions.Count -ne 1 -or $task.Actions[0].Execute -ne $node)) {
        throw 'The previous BAT installation is still registered. See DEPLOY.md before migrating it.'
    }

    if (Test-Path -LiteralPath $root) {
        if ((Get-Item -LiteralPath $root -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "The installation directory must be a regular directory: $root"
        }
    } else {
        New-Item -ItemType Directory -Path $root | Out-Null
    }
    Protect-InstallDirectory -Path $root

    Push-Location -LiteralPath $root
    $locationPushed = $true

    if ($task -and $task.State -in @('Running', 'Queued')) {
        Stop-ScheduledTask -InputObject $task
        for ($attempt = 0; $attempt -lt 30; $attempt++) {
            if ((Get-ScheduledTask -TaskName $taskName -TaskPath '\').State -notin @('Running', 'Queued')) { break }
            Start-Sleep -Milliseconds 500
        }
        if ((Get-ScheduledTask -TaskName $taskName -TaskPath '\').State -in @('Running', 'Queued')) {
            throw 'The previous server could not be stopped.'
        }
    }

    if ((Test-Path -LiteralPath 'installed.ok') -and (Test-Path -LiteralPath '.env')) {
        Write-Host 'Backing up the existing database...'
        Invoke-Node -Arguments @('scripts\backup.js') -AllowedExitCodes @(0, 2)
    }

    Write-Host "Installing to $root"
    & (Join-Path $env:SystemRoot 'System32\robocopy.exe') $PSScriptRoot $root /E /IS /IT /XJ /R:2 /W:1 /NFL /NDL /NJH /NJS /NP /XF setup.ps1
    if ($LASTEXITCODE -ge 8) { throw "File copy failed with exit code $LASTEXITCODE." }

    Invoke-Node -Arguments @('scripts\init-env.mjs', '--prepare-database')
    $portOutput = & $node --env-file=.env -p 'process.env.PORT || 4000'
    $port = 0
    if ($LASTEXITCODE -ne 0 -or -not [int]::TryParse($portOutput, [ref]$port) -or $port -lt 1 -or $port -gt 65535) {
        throw 'PORT in .env must be an integer between 1 and 65535.'
    }
    if (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue) {
        throw "Another process is listening on TCP port $port."
    }

    Write-Host 'Preparing the production database...'
    $env:CHECKPOINT_DISABLE = '1'
    Invoke-Node -Arguments @('node_modules\prisma\build\index.js', 'migrate', 'deploy')
    Invoke-Node -Arguments @('prisma\seed.js', '--bootstrap')

    Write-Host 'Registering automatic startup...'
    $action = New-ScheduledTaskAction -Execute $node -Argument 'scripts\run-production.mjs' -WorkingDirectory $root
    $trigger = New-ScheduledTaskTrigger -AtStartup
    $taskUser = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 `
        -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable -MultipleInstances IgnoreNew `
        -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName $taskName -TaskPath '\' -Action $action -Trigger $trigger `
        -Principal $taskUser -Settings $settings -Force | Out-Null
    Get-NetFirewallRule -Name $firewallRule -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -Name $firewallRule -DisplayName 'Ard Havaleh' -Direction Inbound -Action Allow `
        -Protocol TCP -LocalPort $port -Program $node -Profile Domain,Private -RemoteAddress LocalSubnet | Out-Null

    Start-ScheduledTask -TaskName $taskName -TaskPath '\'
    $url = "http://127.0.0.1:$port"
    $healthy = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        try {
            $healthy = (Invoke-RestMethod -Uri "$url/api/health" -TimeoutSec 2 -UseBasicParsing).ok -eq $true
            if ($healthy) { break }
        } catch { }
        Start-Sleep -Seconds 1
    }
    if (-not $healthy) { throw "The server did not pass its health check. See $root\logs\server.log." }

    Set-Content -LiteralPath 'installed.ok' -Value 'Ard Havaleh' -Encoding ASCII
    Write-Host "Installation complete. Open $url on this server."
    Write-Host "On the factory network use http://SERVER-IP:${port}/"
    if (Test-Path -LiteralPath 'admin-password.txt') {
        Write-Host "Read $root\admin-password.txt, change the password after login, then delete that file."
    }
} finally {
    if ($locationPushed) { Pop-Location }
    if ($locked) { $lock.ReleaseMutex() }
    $lock.Dispose()
}
