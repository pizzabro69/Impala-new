param(
  [string]$SourceRoot = "..\gvimpala.nl",
  [string]$DestinationRoot = ".",
  [string]$TemplatePath = ".\templates\subpage.template.html",
  [string]$PagesRoot = "pages",
  [switch]$IncludeArchives
)

$scriptPath = Join-Path $PSScriptRoot "..\scripts\migrate-old-pages.ps1"

if (-not (Test-Path $scriptPath)) {
  throw "Missing script: $scriptPath"
}

$invokeArgs = @{
  SourceRoot = $SourceRoot
  DestinationRoot = $DestinationRoot
  TemplatePath = $TemplatePath
  PagesRoot = $PagesRoot
}

if ($IncludeArchives) {
  $invokeArgs.IncludeArchives = $true
}

& $scriptPath @invokeArgs
