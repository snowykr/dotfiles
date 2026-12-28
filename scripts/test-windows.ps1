$ErrorActionPreference = 'Stop'

$installer = Join-Path (Split-Path -Parent $PSScriptRoot) 'install-windows.ps1'
$options = @{ NoTools = $true; NoGitConfig = $true }
$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('dotfiles windows test ' + [guid]::NewGuid().ToString('N'))
$startMarker = '# >>> dotfiles powershell >>>'
$endMarker = '# <<< dotfiles powershell <<<'

try {
    [void][System.IO.Directory]::CreateDirectory($tempRoot)
    $profilePath = Join-Path $tempRoot 'Microsoft.PowerShell_profile.ps1'
    $original = (@('# Existing user profile', '$env:DOTFILES_TEST = ''keep me''', '') -join [Environment]::NewLine)
    [System.IO.File]::WriteAllText($profilePath, $original)

    & $installer @options -ProfilePath $profilePath

    $installed = [System.IO.File]::ReadAllText($profilePath)
    $starts = [regex]::Matches($installed, ('(?m)^' + [regex]::Escape($startMarker) + '\r?$'))
    $ends = [regex]::Matches($installed, ('(?m)^' + [regex]::Escape($endMarker) + '\r?$'))
    if ($starts.Count -ne 1 -or $ends.Count -ne 1 -or $starts[0].Index -ge $ends[0].Index) {
        throw 'Expected exactly one complete dotfiles loader block.'
    }
    $bodyStart = $starts[0].Index + $starts[0].Length
    $body = $installed.Substring($bodyStart, $ends[0].Index - $bodyStart)
    if ($body -cnotmatch 'config[\\/]powershell[\\/]profile\.ps1') {
        throw 'The dotfiles loader does not reference config/powershell/profile.ps1.'
    }
    $blockLength = $ends[0].Index + $ends[0].Length - $starts[0].Index
    $unmanaged = $installed.Remove($starts[0].Index, $blockLength)
    if (-not $unmanaged.Contains($original)) {
        throw 'Installing the loader changed the original profile content.'
    }

    $before = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($profilePath))
    & $installer @options -ProfilePath $profilePath
    if ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes($profilePath)) -cne $before) {
        throw 'Reinstalling the loader changed the profile.'
    }

    $missingPath = Join-Path $tempRoot 'missing-profile.ps1'
    & $installer @options -ProfilePath $missingPath -WhatIf
    if (Test-Path -LiteralPath $missingPath) {
        throw 'WhatIf created a profile.'
    }

    $oldUserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    & $installer -GjcDev -NoGitConfig -ProfilePath $missingPath -WhatIf
    if ((Test-Path -LiteralPath $missingPath) -or [Environment]::GetEnvironmentVariable('Path', 'User') -cne $oldUserPath) {
        throw 'GJC preview modified the profile or PATH.'
    }
    $refused = $false
    try { & $installer @options -GjcDev -ProfilePath $missingPath } catch { $refused = $true }
    if (-not $refused -or (Test-Path -LiteralPath $missingPath)) { throw 'GJC setup with NoTools was not refused early.' }

    # Exercise installation and reentry without ever writing the user's registry.
    & {
        $originalPath = $env:Path
        try {
            . $installer -NoTools -NoProfile -NoGitConfig
            $registry = @{ Value = '%SystemRoot%\System32;C:\tools'; Kind = [Microsoft.Win32.RegistryValueKind]::ExpandString; Writes = 0; Reads = 0 }
            function Get-UserPathRegistry {
                $registry.Reads++
                if ($registry.Reads -eq 2 -and $race) { $registry.Value += ';C:\another' }
                return $registry.Clone()
            }
            function Set-UserPathRegistry($Value, $Kind) {
                $registry.Value = $Value; $registry.Kind = $Kind; $registry.Writes++
            }
            $dir = Join-Path $tempRoot 'cmd'
            $race = $true
            $refused = $false
            try { Add-GjcDevPath $dir } catch { $refused = $_.Exception.Message -match 'PATH changed' }
            if (-not $refused -or $registry.Writes) { throw 'Concurrent PATH edit was not protected.' }
            $race = $false
            Add-GjcDevPath $dir
            Add-GjcDevPath $dir.ToUpperInvariant()
            if ($registry.Writes -ne 1 -or $registry.Kind -ne [Microsoft.Win32.RegistryValueKind]::ExpandString -or
                $registry.Value -cne ('%SystemRoot%\System32;C:\tools;C:\another;' + $dir)) {
                throw 'GJC launcher installation changed existing PATH entries or duplicated the launcher.'
            }
            $writes = $registry.Writes
            Add-GjcDevPath (Join-Path $env:SystemRoot 'System32')
            if ($registry.Writes -ne $writes) { throw 'ExpandString PATH entries were not expanded for comparison.' }
            $stringDir = Join-Path $env:SystemRoot 'System32'
            $registry.Value = '%SystemRoot%\System32;C:\tools'
            $registry.Kind = [Microsoft.Win32.RegistryValueKind]::String
            $registry.Writes = 0
            Add-GjcDevPath $stringDir
            if ($registry.Writes -ne 1 -or $registry.Kind -ne [Microsoft.Win32.RegistryValueKind]::String -or
                $registry.Value -cne ('%SystemRoot%\System32;C:\tools;' + $stringDir)) {
                throw 'String PATH entries were expanded or their registry type changed.'
            }
            Add-GjcDevPath $stringDir
            if ($registry.Writes -ne 1) { throw 'Literal launcher PATH entry was duplicated.' }
        } finally { $env:Path = $originalPath }
    }

    $malformedPath = Join-Path $tempRoot 'malformed-profile.ps1'
    [System.IO.File]::WriteAllText($malformedPath, ($original + $startMarker + [Environment]::NewLine))
    $before = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($malformedPath))
    $refused = $false
    try {
        & $installer @options -ProfilePath $malformedPath
    } catch {
        $refused = $true
    }
    if (-not $refused) {
        throw 'The installer did not refuse an unmatched loader marker.'
    }
    if ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes($malformedPath)) -cne $before) {
        throw 'The installer modified the profile with an unmatched loader marker.'
    }

    $originalGlobal = $env:GIT_CONFIG_GLOBAL
    $env:GIT_CONFIG_GLOBAL = Join-Path $tempRoot 'gitconfig'
    try {
        git config --global user.name 'Existing Name'
        if ($LASTEXITCODE) { throw 'Could not seed test identity.' }
        git config --global user.email 'snowykr22@gmail.com'
        if ($LASTEXITCODE) { throw 'Could not seed legacy email.' }
        & $installer -NoTools -NoProfile
        if ((git config --global --get user.email) -cne 'jun.koo@snowy.kr' -or
            (git config --global --get user.name) -cne 'Existing Name') { throw 'Identity migration did not preserve the existing name.' }
        git config --global user.email 'custom@example.test'
        if ($LASTEXITCODE) { throw 'Could not seed custom email.' }
        & $installer -NoTools -NoProfile
        if ((git config --global --get user.email) -cne 'custom@example.test') { throw 'Custom Git email was overwritten.' }
    } finally {
        $env:GIT_CONFIG_GLOBAL = $originalGlobal
    }
    $savedLocalAppData = $env:LOCALAPPDATA
    $savedPath = $env:Path
    $savedBun = $env:BUN_INSTALL
    $savedRepo = $env:GJCDEV_REPO
    $env:LOCALAPPDATA = $tempRoot
    $env:BUN_INSTALL = Join-Path $tempRoot 'custom bun'
    $bunPath = Join-Path $env:BUN_INSTALL 'bin'
    [void][IO.Directory]::CreateDirectory($bunPath)
    try {
        . (Join-Path (Split-Path -Parent $PSScriptRoot) 'config\powershell\profile.ps1')
        if ((Get-Alias gcm).Definition -ne 'Invoke-DotfilesGitCommit' -or
            (Get-Alias gc).Definition -ne 'Get-Content' -or
            (Get-Alias ni).Definition -ne 'New-Item') { throw 'Unexpected PowerShell alias mapping.' }
        if ($bunPath -notin ($env:Path -split ';')) { throw 'The custom Bun bin directory is missing from PATH.' }
        foreach ($shortcut in 'll', 'la', 'tsw', 'tnw', 'tkw', 'ocrc', 'omorc') {
            if (Get-Command $shortcut -CommandType Alias,Function -ErrorAction SilentlyContinue) {
                throw "Removed shortcut is still loaded: $shortcut"
            }
        }
        $env:GJCDEV_REPO = Join-Path $tempRoot 'dev repo'
        $cli = Join-Path $env:GJCDEV_REPO 'packages\coding-agent\src\cli.ts'
        $cmd = Join-Path (Split-Path -Parent $PSScriptRoot) 'config\cmd\gjcdev.cmd'
        [IO.File]::WriteAllLines((Join-Path $bunPath 'bun.cmd'), @('@echo off', 'echo %~1', 'echo %~2', 'echo %~3', 'exit /b 17'))
        $refused = $false
        try { gjcdev --version } catch { $refused = $_.Exception.Message -match 'gjcdev update' }
        if (-not $refused -or (Test-Path $env:GJCDEV_REPO)) { throw 'Missing checkout triggered an implicit installation.' }
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $cli))
        [IO.File]::WriteAllText($cli, '')
        foreach ($launcher in 'gjcdev', $cmd) {
            $output = & $launcher --flag 'two words'
            if ($LASTEXITCODE -ne 17 -or $output[0] -cne $cli -or $output[1] -cne '--flag' -or $output[2] -cne 'two words') {
                throw "CLI argument or exit code lost: $launcher"
            }
            $output = & $launcher update
            if ($LASTEXITCODE -ne 17 -or $output[0] -cne (Join-Path $PSScriptRoot 'update-gjcdev.mjs') -or $output[1] -cne $env:GJCDEV_REPO) {
                throw "Incorrect GJC updater invocation: $launcher"
            }
        }
        $cmdDir = Join-Path $tempRoot 'launcher!'
        Copy-Item -LiteralPath (Split-Path -Parent $cmd) -Destination $cmdDir -Recurse
        $savedCmdPath = $env:Path
        try {
            # Invalid usage must return before profile loading, even in a path containing '!'.
            $env:Path = "$cmdDir;$env:SystemRoot\System32\WindowsPowerShell\v1.0;$env:SystemRoot\System32"
            $usage = & $env:ComSpec /d /v:on /c 'set ERRORLEVEL=0&gjcdev update extra 2>&1'
            if ($LASTEXITCODE -ne 2 -or ($usage -join "`n") -notmatch 'Usage: gjcdev update') {
                throw "CMD launcher did not preserve the usage exit code through PATH: $LASTEXITCODE"
            }
        } finally { $env:Path = $savedCmdPath }
        Push-Location -LiteralPath $tempRoot
        try {
            h
            if ((Get-Location).Path -ne $HOME) { throw 'h did not go home.' }
            Set-Location -LiteralPath $tempRoot
            mc 'shortcut checkout'
            if ((Get-Location).Path -ne (Join-Path $tempRoot 'shortcut checkout')) { throw 'mc did not change directory.' }
            git init --quiet
            if ($LASTEXITCODE) { throw 'Could not create shortcut test checkout.' }
            git config user.name Test
            git config user.email test@example.test
            [IO.File]::WriteAllText((Join-Path $PWD.Path 'file with spaces.txt'), 'test')
            ga 'file with spaces.txt'
            if ($LASTEXITCODE) { throw 'ga did not stage the file.' }
            gcm 'shortcut commit with spaces'
            if ($LASTEXITCODE -or (git log -1 --format=%s) -cne 'shortcut commit with spaces') { throw 'gcm did not commit.' }
            if (-not ((gs --short --branch) -match '^## ')) { throw 'gs did not forward status arguments.' }
        } finally { Pop-Location }
    } finally {
        $env:LOCALAPPDATA = $savedLocalAppData
        $env:Path = $savedPath
        $env:BUN_INSTALL = $savedBun
        $env:GJCDEV_REPO = $savedRepo
    }
    Write-Output 'Windows installer, identity and shortcut tests passed.'
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force
    }
}
