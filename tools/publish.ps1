<#
.SYNOPSIS
    Publish a jar into the my-maven static Maven repository.

.DESCRIPTION
    Default mode is device independent: the script shallow-clones the repository
    into a temporary directory, stages the artifact there, then commits and
    pushes. No local clone of my-maven is needed, so it works the same from any
    machine or CI runner.

    Staged layout under maven/:
        <group as path>/<artifact>/<version>/<artifact>-<version>.jar
                                            .pom
                                            .jar.sha1
                                            .pom.sha1
        <group as path>/<artifact>/maven-metadata.xml

    Publishing the same coordinate twice is refused unless -Force is passed.

.PARAMETER Local
    Stage into the checkout this script lives in and do not push. For
    maintaining the repository itself.

.PARAMETER RepoPath
    Stage into an already existing checkout at that path, then commit and push
    unless -NoPush is given.

.EXAMPLE
    .\tools\publish.ps1 -Jar D:\build\depthsupdate-1.12.2-1.0.0.jar `
        -Group sayys.depthsupdate -Artifact depthsupdate -Version 1.12.2-1.0.0 `
        -Name "Depths Update" -Url https://github.com/DollanITH/Depths-Update `
        -License "GNU Affero General Public License v3.0" `
        -LicenseUrl https://www.gnu.org/licenses/agpl-3.0.html -Developer DollanITH

.EXAMPLE
    .\tools\publish.ps1 -Jar D:\build\x.jar -Group sayys -Artifact ccapi -Version 0.1.0 -NoPush

.EXAMPLE
    .\tools\publish.ps1 -MetadataOnly
#>
param(
    [string]$Jar = "",
    [string]$Group = "",
    [string]$Artifact = "",
    [string]$Version = "",
    [string]$BaseVersion = "",
    [string]$Commit = "",
    [string]$Name = "",
    [string]$Description = "",
    [string]$Url = "",
    [string]$License = "",
    [string]$LicenseUrl = "",
    [string]$Developer = "",
    [hashtable]$Properties = @{},
    [string]$ForkRepo = "",
    [string]$UpstreamRepo = "",
    [string]$RepoUrl = "https://github.com/jhxiaochen/my-maven.git",
    [string]$RepoPath = "",
    [string]$Branch = "main",
    [switch]$Local,
    [switch]$NoPush,
    [switch]$MetadataOnly,
    [switch]$Force,
    [switch]$KeepTemp
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$separator = [IO.Path]::DirectorySeparatorChar

function ConvertTo-Xml {
    param([string]$Text)
    return [Security.SecurityElement]::Escape($Text)
}

# Numeric key so that 6.1.11 sorts after 6.1.2 instead of losing a string compare.
function ConvertTo-VersionKey {
    param([string]$Value)
    $match = [regex]::Match($Value, '^\d+(?:\.\d+)*')
    if (-not $match.Success) { return [long]0 }
    $parts = @($match.Value.Split('.') | ForEach-Object { [long]$_ })
    $key = [long]0
    for ($i = 0; $i -lt 4; $i++) {
        $part = if ($i -lt $parts.Count) { $parts[$i] } else { 0 }
        if ($part -gt 999) { $part = 999 }
        $key = $key * 1000 + $part
    }
    return $key
}

function Write-MavenMetadata {
    param([string]$ArtifactDir, [string]$GroupId, [string]$ArtifactId)

    $dirs = @(Get-ChildItem -LiteralPath $ArtifactDir -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName "$ArtifactId-$($_.Name).pom") })
    if ($dirs.Count -eq 0) { return $null }

    # latest/release mean "most recently deployed", not "highest version number".
    $latest = ($dirs | Sort-Object -Property LastWriteTimeUtc | Select-Object -Last 1).Name
    $ordered = @($dirs.Name | Sort-Object -Property @{ Expression = { ConvertTo-VersionKey $_ } }, @{ Expression = { $_ } })
    $lastUpdated = (Get-Date).ToUniversalTime().ToString("yyyyMMddHHmmss")

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('<?xml version="1.0" encoding="UTF-8"?>')
    $lines.Add('<metadata>')
    $lines.Add("  <groupId>$(ConvertTo-Xml $GroupId)</groupId>")
    $lines.Add("  <artifactId>$(ConvertTo-Xml $ArtifactId)</artifactId>")
    $lines.Add('  <versioning>')
    $lines.Add("    <latest>$(ConvertTo-Xml $latest)</latest>")
    $lines.Add("    <release>$(ConvertTo-Xml $latest)</release>")
    $lines.Add('    <versions>')
    foreach ($item in $ordered) { $lines.Add("      <version>$(ConvertTo-Xml $item)</version>") }
    $lines.Add('    </versions>')
    $lines.Add("    <lastUpdated>$lastUpdated</lastUpdated>")
    $lines.Add('  </versioning>')
    $lines.Add('</metadata>')

    [IO.File]::WriteAllText((Join-Path $ArtifactDir 'maven-metadata.xml'), ($lines -join "`n") + "`n", $utf8)
    return $latest
}

function Invoke-Git {
    param([string]$WorkTree, [string[]]$Arguments, [switch]$AllowFailure)
    $output = & git -C $WorkTree @Arguments 2>&1
    if ($LASTEXITCODE -ne 0 -and -not $AllowFailure) {
        throw ("git {0} failed in {1}:{2}{3}" -f ($Arguments -join ' '), $WorkTree, "`n", ($output -join "`n"))
    }
    return $output
}

function Publish-Artifact {
    param([string]$MavenDir)

    if (-not $Jar) { throw "missing -Jar (or pass -MetadataOnly)" }
    if (-not (Test-Path -LiteralPath $Jar)) { throw "jar not found: $Jar" }
    if (-not $Group -or -not $Artifact) { throw "missing -Group and/or -Artifact" }

    $commitId = $Commit
    if (-not $commitId) {
        $weDir = $env:WORLDEDIT_REPO
        if (-not $weDir) { $weDir = "E:\WorldEdit\we" }
        if (Test-Path -LiteralPath $weDir) {
            $commitId = (& git -C $weDir rev-parse --short=8 HEAD).Trim()
        }
    }
    if (-not $commitId) { $commitId = "unknown" }

    if (-not $Version) {
        $base = if ($BaseVersion) { $BaseVersion } else { "0.0.0" }
        $Version = "$base-dev-$commitId"
    }

    $isWorldEdit = ($Artifact -eq 'worldedit-forge-mc1.12.2')
    $buildDate = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

    if ($isWorldEdit) {
        if (-not $ForkRepo) { $ForkRepo = "https://github.com/DollanITH/WorldEdit" }
        if (-not $UpstreamRepo) { $UpstreamRepo = "https://github.com/EngineHub/WorldEdit" }
        if (-not $Name) { $Name = "WorldEdit Forge 1.12.2 (height-extended fork, $commitId)" }
        if (-not $Description) {
            $Description = "WorldEdit $BaseVersion Forge platform module rebuilt from the height-extended fork at commit $commitId on $buildDate. Compile-time only; Forge classes come from the mod loader at runtime."
        }
        if (-not $Url) { $Url = $ForkRepo }
        if (-not $License) { $License = "GNU General Public License v3.0 (WorldEdit as a whole)" }
        if (-not $LicenseUrl) { $LicenseUrl = "https://www.gnu.org/licenses/gpl-3.0.html" }
        if (-not $Properties.ContainsKey('worldedit.fork.commit')) { $Properties['worldedit.fork.commit'] = $commitId }
        if (-not $Properties.ContainsKey('worldedit.fork.build.date')) { $Properties['worldedit.fork.build.date'] = $buildDate }
        if (-not $Properties.ContainsKey('worldedit.upstream.source')) { $Properties['worldedit.upstream.source'] = $UpstreamRepo }
    }

    if (-not $Name) { $Name = "$Artifact $Version" }
    if (-not $Description) { $Description = "$Artifact $Version" }

    $developerId = $Developer
    $developerName = $Developer
    if ($isWorldEdit -and -not $Developer) {
        $developerId = 'DollanITH'
        $developerName = 'DollanITH fork maintainer'
    }

    $groupPath = $Group -replace '\.', $separator
    $artifactDir = Join-Path (Join-Path $MavenDir $groupPath) $Artifact
    $targetDir = Join-Path $artifactDir $Version
    $jarName = "$Artifact-$Version.jar"
    $pomName = "$Artifact-$Version.pom"
    $targetJar = Join-Path $targetDir $jarName
    $targetPom = Join-Path $targetDir $pomName

    if ((Test-Path -LiteralPath $targetJar) -and -not $Force) {
        throw "coordinate already published: $targetJar. Bump the version, or pass -Force to overwrite."
    }

    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
    Copy-Item -LiteralPath $Jar -Destination $targetJar -Force

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('<?xml version="1.0" encoding="UTF-8"?>')
    $lines.Add('<project xmlns="http://maven.apache.org/POM/4.0.0"')
    $lines.Add('         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"')
    $lines.Add('         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 http://maven.apache.org/xsd/maven-4.0.0.xsd">')
    $lines.Add('  <modelVersion>4.0.0</modelVersion>')
    $lines.Add('')
    $lines.Add("  <groupId>$(ConvertTo-Xml $Group)</groupId>")
    $lines.Add("  <artifactId>$(ConvertTo-Xml $Artifact)</artifactId>")
    $lines.Add("  <version>$(ConvertTo-Xml $Version)</version>")
    $lines.Add('  <packaging>jar</packaging>')
    $lines.Add('')
    $lines.Add("  <name>$(ConvertTo-Xml $Name)</name>")
    $lines.Add("  <description>$(ConvertTo-Xml $Description)</description>")
    if ($Url) { $lines.Add("  <url>$(ConvertTo-Xml $Url)</url>") }
    if ($License) {
        $lines.Add('')
        $lines.Add('  <licenses>')
        $lines.Add('    <license>')
        $lines.Add("      <name>$(ConvertTo-Xml $License)</name>")
        if ($LicenseUrl) { $lines.Add("      <url>$(ConvertTo-Xml $LicenseUrl)</url>") }
        $lines.Add('      <distribution>repo</distribution>')
        $lines.Add('    </license>')
        $lines.Add('  </licenses>')
    }
    if ($developerId) {
        $lines.Add('')
        $lines.Add('  <developers>')
        $lines.Add('    <developer>')
        $lines.Add("      <id>$(ConvertTo-Xml $developerId)</id>")
        $lines.Add("      <name>$(ConvertTo-Xml $developerName)</name>")
        if ($Url) { $lines.Add("      <url>$(ConvertTo-Xml $Url)</url>") }
        $lines.Add('    </developer>')
        $lines.Add('  </developers>')
    }
    if ($Properties.Count -gt 0) {
        $lines.Add('')
        $lines.Add('  <properties>')
        foreach ($key in ($Properties.Keys | Sort-Object)) {
            $tag = ConvertTo-Xml $key
            $lines.Add("    <$tag>$(ConvertTo-Xml ([string]$Properties[$key]))</$tag>")
        }
        $lines.Add('  </properties>')
    }
    $lines.Add('</project>')

    [IO.File]::WriteAllText($targetPom, ($lines -join "`n") + "`n", $utf8)

    foreach ($file in @($targetJar, $targetPom)) {
        $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA1).Hash.ToLower()
        [IO.File]::WriteAllText("$file.sha1", $hash, $utf8)
    }

    $latest = Write-MavenMetadata -ArtifactDir $artifactDir -GroupId $Group -ArtifactId $Artifact

    Write-Output "staged:    $targetDir"
    Write-Output "coordinate: $Group`:$Artifact`:$Version"
    Write-Output "metadata:   latest=$latest"
}

function Update-AllMetadata {
    param([string]$MavenDir)
    $artifactDirs = @(Get-ChildItem -LiteralPath $MavenDir -Filter '*.pom' -Recurse -File |
        ForEach-Object { Split-Path -Parent $_.DirectoryName } | Sort-Object -Unique)
    if ($artifactDirs.Count -eq 0) { throw "no staged artifacts found under $MavenDir" }

    foreach ($artifactDir in $artifactDirs) {
        $artifactId = Split-Path -Leaf $artifactDir
        $groupPath = [IO.Path]::GetRelativePath($MavenDir, (Split-Path -Parent $artifactDir))
        $groupId = $groupPath -replace '[\\/]', '.'
        $latest = Write-MavenMetadata -ArtifactDir $artifactDir -GroupId $groupId -ArtifactId $artifactId
        if ($latest) {
            Write-Output "metadata: $groupId`:$artifactId -> $latest"
        }
    }
}

function Push-ArtifactCommit {
    param([string]$WorkTree, [string]$Message)
    $status = Invoke-Git -WorkTree $WorkTree -Arguments @('status', '--porcelain')
    if (-not $status) {
        Write-Output "nothing to commit"
        return
    }
    $userName = (& git config --global user.name 2>$null)
    if (-not $userName) { $userName = 'maven-publish' }
    $userEmail = (& git config --global user.email 2>$null)
    if (-not $userEmail) { $userEmail = 'maven-publish@users.noreply.github.com' }

    Invoke-Git -WorkTree $WorkTree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -WorkTree $WorkTree -Arguments @('-c', "user.name=$userName", '-c', "user.email=$userEmail", 'commit', '-m', $Message) | Out-Null

    $pushed = $false
    for ($attempt = 1; $attempt -le 2; $attempt++) {
        & git -C $WorkTree push origin "HEAD:$Branch" 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { $pushed = $true; break }
        Write-Output "push rejected, rebasing on origin/$Branch (attempt $attempt)"
        Invoke-Git -WorkTree $WorkTree -Arguments @('pull', '--rebase', 'origin', $Branch) | Out-Null
    }
    if (-not $pushed) { throw "git push failed after retry" }
    Write-Output "pushed to $Branch"
}

$tempClone = $null
try {
    if ($Local) {
        $workTree = Split-Path -Parent $PSScriptRoot
    }
    elseif ($RepoPath) {
        $workTree = (Resolve-Path -LiteralPath $RepoPath).Path
    }
    else {
        $tempClone = Join-Path ([IO.Path]::GetTempPath()) ("my-maven-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
        Write-Output "cloning $RepoUrl ($Branch) into $tempClone"
        & git clone --depth 1 --branch $Branch $RepoUrl $tempClone 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "git clone failed: $RepoUrl ($Branch)" }
        $workTree = $tempClone
    }

    $mavenDir = Join-Path $workTree 'maven'

    if ($MetadataOnly) {
        New-Item -ItemType Directory -Force -Path $mavenDir | Out-Null
        Update-AllMetadata -MavenDir $mavenDir
    }
    else {
        Publish-Artifact -MavenDir $mavenDir
    }

    if (-not $Local -and -not $NoPush) {
        $message = if ($MetadataOnly) { 'Refresh maven metadata' } else { "Publish $Group`:$Artifact`:$Version" }
        Push-ArtifactCommit -WorkTree $workTree -Message $message
    }
    elseif ($NoPush) {
        Write-Output "staged in $workTree (not pushed)"
    }
}
finally {
    if ($tempClone -and (Test-Path -LiteralPath $tempClone) -and -not $KeepTemp) {
        Remove-Item -LiteralPath $tempClone -Recurse -Force -ErrorAction SilentlyContinue
    }
    elseif ($tempClone -and $KeepTemp) {
        Write-Output "kept temp clone: $tempClone"
    }
}
