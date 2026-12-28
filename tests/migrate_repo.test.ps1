$ErrorActionPreference = 'Stop'
$root = Join-Path ([System.IO.Path]::GetTempPath()) ("migration-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
$script = Join-Path $PSScriptRoot '../migrate_repo.ps1'

function Invoke-TestGit([string[]]$GitArguments) {
    & git.exe @GitArguments
    if ($LASTEXITCODE -ne 0) { throw "Fixture Git command failed ($LASTEXITCODE)." }
}

function Assert-EmptyTemp {
    if (@(Get-ChildItem -LiteralPath $migrationTemp -Force).Count -ne 0) {
        throw 'Migration left temporary files.'
    }
}

try {
    $source = Join-Path $root 'source repository'
    $destination = Join-Path $root 'destination.git'
    $migrationTemp = Join-Path $root 'migration temp'
    $caller = Join-Path $root 'caller'
    $sentinel = Join-Path $caller 'keep.git'
    New-Item -ItemType Directory -Path $source, $migrationTemp, $caller, $sentinel | Out-Null
    Set-Content -LiteralPath (Join-Path $sentinel 'keep.txt') -Value 'preserve'
    Invoke-TestGit @('-C', $source, 'init', '-b', 'main')
    Invoke-TestGit @('-C', $source, '-c', 'user.name=Test', '-c', 'user.email=test@example.invalid', 'commit', '--allow-empty', '-m', 'Initial')
    Invoke-TestGit @('-C', $source, 'branch', 'feature')
    Invoke-TestGit @('-C', $source, 'tag', 'v1')
    Invoke-TestGit @('init', '--bare', $destination)

    # Dummy HTTPS endpoints rewrite exclusively to local temporary repositories.
    # Protocol restriction prohibits any actual HTTP/SSH network calls.
    $env:GIT_ALLOW_PROTOCOL = 'file'
    $env:GIT_CONFIG_COUNT = '2'
    $env:GIT_CONFIG_KEY_0 = "url.$(([uri]$source).AbsoluteUri).insteadOf"
    $env:GIT_CONFIG_VALUE_0 = 'https://source.example.invalid/repo.git'
    $env:GIT_CONFIG_KEY_1 = "url.$(([uri]$destination).AbsoluteUri).insteadOf"
    $env:GIT_CONFIG_VALUE_1 = 'https://target.example.invalid/repo.git'
    $env:TEMP = $migrationTemp
    $env:TMP = $migrationTemp

    Push-Location $caller
    try {
        & $script -SourceUrl $env:GIT_CONFIG_VALUE_0 -DestinationUrl $env:GIT_CONFIG_VALUE_1
        foreach ($ref in @('refs/heads/main', 'refs/heads/feature', 'refs/tags/v1')) {
            Invoke-TestGit @('-C', $destination, 'show-ref', '--verify', $ref)
        }
        Assert-EmptyTemp

        $rejected = $false
        try {
            & $script -SourceUrl 'ext::invalid' -DestinationUrl $env:GIT_CONFIG_VALUE_1
        } catch {
            if ($_.Exception.Message -notlike 'Use an HTTPS or SSH*') { throw }
            $rejected = $true
        }
        if (-not $rejected) { throw 'Unexpectedly accepted unsupported URL.' }
        Assert-EmptyTemp

        # The nonexistent dummy URL cannot access the network.
        $failed = $false
        try {
            & $script -SourceUrl 'https://missing.example.invalid/unknown.git' -DestinationUrl $env:GIT_CONFIG_VALUE_1
        } catch {
            if ($_.Exception.Message -notlike 'Git command failed*') { throw }
            $failed = $true
        }
        if (-not $failed) { throw 'Expected a clone failure.' }
        Assert-EmptyTemp
        if ((Get-Content -LiteralPath (Join-Path $sentinel 'keep.txt')) -ne 'preserve') {
            throw 'Caller directory was modified.'
        }
    } finally {
        Pop-Location
    }
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}

# Expected Git failure is caught above; report success only after every assertion.
exit 0
