# Migrate branches and tags between two Git repositories.
[CmdletBinding()]
param(
    [string]$SourceUrl,
    [string]$DestinationUrl
)

$ErrorActionPreference = 'Stop'

function Assert-GitUrl([string]$Url) {
    # Permit the HTTPS and SSH forms used by Git hosting services.
    $hostName = '[A-Za-z0-9][A-Za-z0-9.-]*'
    $user = '[A-Za-z0-9._-]+'
    $path = '[A-Za-z0-9._~%/+@-]+'
    if ($Url -notmatch "^https://${hostName}(?::[0-9]{1,5})?/${path}$" -and
        $Url -notmatch "^ssh://(?:${user}@)?${hostName}(?::[0-9]{1,5})?/${path}$" -and
        $Url -notmatch "^${user}@${hostName}:${path}$") {
        throw 'Use an HTTPS or SSH Git repository URL, without embedded credentials.'
    }
}

function Invoke-Git([string[]]$GitArguments) {
    & $gitExecutable @GitArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Git command failed with exit code $LASTEXITCODE."
    }
}

if (-not $SourceUrl) { $SourceUrl = Read-Host 'Enter the GitLab repository URL' }
if (-not $DestinationUrl) { $DestinationUrl = Read-Host 'Enter the Bitbucket repository SSH URL' }
Assert-GitUrl $SourceUrl
Assert-GitUrl $DestinationUrl

$gitExecutable = (Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$work = Join-Path ([System.IO.Path]::GetTempPath()) ("git-migration-" + [guid]::NewGuid().ToString('N'))
# Do not reuse a pre-existing directory; only clean up after successful creation.
New-Item -ItemType Directory -Path $work -ErrorAction Stop | Out-Null
try {
    $repository = Join-Path $work 'source.git'
    Invoke-Git @('clone', '--bare', '--', $SourceUrl, $repository)
    Invoke-Git @('-C', $repository, 'remote', 'add', 'bitbucket', $DestinationUrl)
    Invoke-Git @('-C', $repository, 'push', '--all', 'bitbucket')
    Invoke-Git @('-C', $repository, 'push', '--tags', 'bitbucket')
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
