#Requires -Version 5.0
<#
.SYNOPSIS
    ccnest installer for Windows. Runs install.sh through Git Bash.
#>

$ErrorActionPreference = 'Stop'

function ConvertTo-BashPath {
    param([string]$Path)
    $p = $Path -replace '\\', '/'
    if ($p -match '^([A-Za-z]):/(.*)$') {
        $drive = $Matches[1].ToLower()
        $rest = $Matches[2]
        $p = "/$drive/$rest"
    }
    return $p
}

function Find-GitBash {
    $candidates = @(
        "$env:ProgramFiles\Git\bin\bash.exe",
        "$env:ProgramFiles\Git\usr\bin\bash.exe",
        "${env:ProgramFiles(x86)}\Git\bin\bash.exe",
        "${env:ProgramFiles(x86)}\Git\usr\bin\bash.exe",
        "$env:LocalAppData\Programs\Git\bin\bash.exe",
        "$env:LocalAppData\Programs\Git\usr\bin\bash.exe"
    )

    foreach ($path in $candidates) {
        if ($path -and (Test-Path -LiteralPath $path)) {
            return $path
        }
    }

    $cmd = Get-Command bash.exe -ErrorAction SilentlyContinue
    foreach ($entry in @($cmd)) {
        if (-not $entry) { continue }
        $source = $entry.Source
        if ([string]::IsNullOrEmpty($source)) { continue }
        if ($source -match '\\System32\\bash\.exe$') { continue }  # skip WSL
        if ($source -match '\\WindowsApps\\') { continue }         # skip WSL store alias
        if (Test-Path -LiteralPath $source) {
            return $source
        }
    }

    return $null
}

$tempDir = $null
try {
    $bash = Find-GitBash
    if (-not $bash) {
        Write-Host ""
        Write-Host "ERROR: Git Bash was not found on this system." -ForegroundColor Red
        Write-Host ""
        Write-Host "ccnest requires Git for Windows (which provides Git Bash)."
        Write-Host "Install it from: https://git-scm.com/download/win"
        Write-Host ""
        Write-Host "After installing, re-run this command."
        exit 1
    }

    Write-Host "Found Git Bash: $bash"

    $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("ccnest-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

    $installSh = Join-Path $tempDir 'install.sh'
    $url = 'https://raw.githubusercontent.com/mertkilic0111/ccnest/main/bin/install.sh'

    Write-Host "Downloading install.sh ..."
    Invoke-WebRequest -Uri $url -OutFile $installSh -UseBasicParsing

    # Convert Windows paths to Git-Bash-friendly paths (C:\foo -> /c/foo)
    $scriptPath = ConvertTo-BashPath $installSh
    $cwdBash = ConvertTo-BashPath (Get-Location).Path

    Write-Host "Running installer in: $cwdBash"
    Write-Host "Installer script: $scriptPath"
    Write-Host ""

    # Escape single quotes for safe single-quoted bash embedding
    $cwdEsc = $cwdBash -replace "'", "'\''"
    $scriptEsc = $scriptPath -replace "'", "'\''"

    & $bash -c "cd '$cwdEsc' && bash '$scriptEsc'"
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        Write-Host ""
        Write-Host "install.sh exited with code $code" -ForegroundColor Red
        exit $code
    }
}
finally {
    if ($tempDir -and (Test-Path -LiteralPath $tempDir)) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
