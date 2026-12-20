# Convenience entry point kept for the existing WorldEdit workflow.
# Everything else (or any publish that must not depend on a local clone) should
# call .\tools\publish.ps1 directly.
#
# By default this clones the repository into a temporary directory, stages the
# artifact, commits and pushes. Pass -Local to stage into this checkout instead.

param(
    [string]$Jar = "",
    [string]$Version = "",
    [string]$Commit = "",
    [string]$BaseVersion = "6.1.11",
    [string]$Group = "dev.xy177.worldedit",
    [string]$Artifact = "worldedit-forge-mc1.12.2",
    [string]$ForkRepo = "https://github.com/DollanITH/WorldEdit",
    [string]$UpstreamRepo = "https://github.com/EngineHub/WorldEdit",
    [switch]$Local,
    [switch]$NoPush,
    [switch]$MetadataOnly,
    [switch]$Force
)

& (Join-Path $PSScriptRoot 'tools\publish.ps1') @PSBoundParameters
