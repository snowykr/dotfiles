if ($args.Count -and $args[0] -ceq 'update' -and $args.Count -ne 1) {
    [Console]::Error.WriteLine('Usage: gjcdev update')
    exit 2
}

$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'powershell\profile.ps1')
# Resolve only a function; never redispatch to this launcher through PATH.
$shortcut = Get-Command gjcdev -CommandType Function -ErrorAction Stop
& $shortcut @args
exit $LASTEXITCODE
