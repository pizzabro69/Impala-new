param(
  [string]$SourceRoot = "..\gvimpala.nl",
  [string]$DestinationRoot = ".",
  [string]$TemplatePath = ".\templates\subpage.template.html",
  [string]$PagesRoot = "pages",
  [switch]$IncludeArchives
)

$ErrorActionPreference = "Stop"

function Get-NormalizedPath([string]$Path) {
  return [System.IO.Path]::GetFullPath($Path)
}

function Get-RootPrefix([string]$RelativeDir, [int]$BaseDepth = 0) {
  if ([string]::IsNullOrWhiteSpace($RelativeDir)) {
    return ""
  }

  $parts = $RelativeDir -split "[\\/]" | Where-Object { $_ -ne "" }
  $depth = $parts.Count + $BaseDepth
  if ($depth -le 0) {
    return ""
  }

  return ("../" * $depth)
}

function ConvertTo-MigratedContentHtml([string]$Html) {
  if ([string]::IsNullOrWhiteSpace($Html)) {
    return ""
  }

  $clean = [regex]::Replace($Html, "(?is)\[(?:/)?fusion[^\]]*\]", "")
  $clean = [regex]::Replace($clean, '(?is)<span class="entry-title rich-snippet-hidden">.*?</span>', "")
  $clean = [regex]::Replace($clean, '(?is)<span class="vcard rich-snippet-hidden">.*?</span>', "")
  $clean = [regex]::Replace($clean, '(?is)<span class="updated rich-snippet-hidden">.*?</span>', "")

  return $clean.Trim()
}

function ConvertTo-LinkPaths([string]$Html) {
  if ([string]::IsNullOrWhiteSpace($Html)) {
    return ""
  }

  $rewritten = [regex]::Replace($Html, '(?i)\.htm(?=([#?"'']|$))', '.html')

  return [regex]::Replace(
    $rewritten,
    '(?is)(href|src)=(["''])([^"'']+)\2',
    {
      param($match)

      $attr = $match.Groups[1].Value
      $quote = $match.Groups[2].Value
      $url = $match.Groups[3].Value

      if ($url -match "^(#|mailto:|tel:|https?://|//|data:|javascript:)") {
        return "$attr=$quote$url$quote"
      }

      $normalized = $url -replace "\\", "/"

      if ($normalized -match "(^|/)wp-content/" -or $normalized -match "(^|/)wp-includes/") {
        $normalized = $normalized -replace "^\.\./", ""
        $normalized = $normalized -replace "^\./", ""
        $normalized = $normalized -replace "^/", ""
        return ($attr + "=" + $quote + "https://gvimpala.nl/" + $normalized + $quote)
      }

      return "$attr=$quote$normalized$quote"
    }
  )
}

function ConvertTo-ShellLinkPaths([string]$Html, [string]$Prefix) {
  if ([string]::IsNullOrWhiteSpace($Html) -or [string]::IsNullOrEmpty($Prefix)) {
    return $Html
  }

  return [regex]::Replace(
    $Html,
    '(?is)(href|src)=(["''])([^"'']+)(["''])',
    {
      param($match)

      $attr = $match.Groups[1].Value
      $openQuote = $match.Groups[2].Value
      $url = $match.Groups[3].Value
      $closeQuote = $match.Groups[4].Value

      if ($url -match '^(#|mailto:|tel:|https?://|//|data:|javascript:)') {
        return ($attr + '=' + $openQuote + $url + $closeQuote)
      }

      $normalized = $url -replace '\\', '/'
      if ($normalized.StartsWith('/')) {
        $normalized = $normalized.TrimStart('/')
      }

      return ($attr + '=' + $openQuote + $Prefix + $normalized + $closeQuote)
    }
  )
}

function Get-DocumentPageTitle([string]$Html, [string]$FallbackTitle) {
  $h1 = [regex]::Match($Html, '(?is)<h1[^>]*class="[^"]*entry-title[^"]*"[^>]*>(.*?)</h1>')
  if ($h1.Success) {
    $title = [System.Net.WebUtility]::HtmlDecode(($h1.Groups[1].Value -replace "<[^>]+>", "")).Trim()
    if ($title) {
      return $title
    }
  }

  $titleTag = [regex]::Match($Html, "(?is)<title>(.*?)</title>")
  if ($titleTag.Success) {
    $raw = [System.Net.WebUtility]::HtmlDecode(($titleTag.Groups[1].Value -replace "<[^>]+>", "")).Trim()
    if ($raw) {
      return ($raw -split "\|", 2)[0].Trim()
    }
  }

  return $FallbackTitle
}

function New-SubpageDocument(
  [string]$Template,
  [string]$PageTitle,
  [string]$RootPrefix,
  [string]$Navbar,
  [string]$LegacyContent,
  [string]$Footer
) {
  return $Template.Replace("{{PAGE_TITLE}}", $PageTitle).
    Replace("{{ROOT_PREFIX}}", $RootPrefix).
    Replace("{{NAVBAR}}", $Navbar).
    Replace("{{LEGACY_CONTENT}}", $LegacyContent).
    Replace("{{FOOTER}}", $Footer)
}

$SourceRoot = Get-NormalizedPath $SourceRoot
$DestinationRoot = Get-NormalizedPath $DestinationRoot

if (-not [System.IO.Path]::IsPathRooted($TemplatePath)) {
  $TemplatePath = Join-Path $DestinationRoot $TemplatePath
}

$TemplatePath = Get-NormalizedPath $TemplatePath

if (-not (Test-Path $SourceRoot)) {
  throw "SourceRoot not found: $SourceRoot"
}
if (-not (Test-Path $TemplatePath)) {
  throw "TemplatePath not found: $TemplatePath"
}

$templateRaw = Get-Content $TemplatePath -Raw -Encoding UTF8

$newHomePath = Join-Path $DestinationRoot "index.html"
if (-not (Test-Path $newHomePath)) {
  throw "Could not find new site homepage at: $newHomePath"
}

$newHomeRaw = Get-Content $newHomePath -Raw -Encoding UTF8
$navbarMatch = [regex]::Match($newHomeRaw, '(?is)<nav class="navbar">.*?</nav>')
$footerMatch = [regex]::Match($newHomeRaw, '(?is)<footer class="footer">.*?</footer>')

if (-not $navbarMatch.Success -or -not $footerMatch.Success) {
  throw "Could not extract navbar/footer from new homepage."
}

$navbar = $navbarMatch.Value
$footer = $footerMatch.Value

$excludePattern = "(\\|/)(wp-content|wp-includes|wp-json|author|avatar|category|comments|feed|recaptcha)(\\|/)"
$indexFiles = Get-ChildItem -Path $SourceRoot -Filter "index.htm" -Recurse -File

if (-not $IncludeArchives) {
  $indexFiles = $indexFiles | Where-Object {
    $_.FullName -notmatch $excludePattern -and
    $_.FullName -notmatch "(\\|/)lustrum(\\|/)embed(\\|/)" -and
    $_.FullName -notmatch "(\\|/)agenda(\\|/)\d{4}-\d{2}-\d{2}(\\|/)" -and
    $_.FullName -notmatch "(\\|/)\d{4}(\\|/)\d{2}(\\|/)\d{2}(\\|/)"
  }
}

$converted = 0
$skipped = 0

foreach ($file in $indexFiles) {
  $relativePath = $file.FullName.Substring($SourceRoot.Length).TrimStart([char[]]@('\', '/'))

  if ($relativePath -ieq "index.htm") {
    continue
  }

  $relativeDir = [System.IO.Path]::GetDirectoryName($relativePath)
  if ([string]::IsNullOrWhiteSpace($relativeDir)) {
    continue
  }

  $fallbackTitle = ($relativeDir -split "[\\/]")[-1] -replace "-", " "
  $oldPageRaw = Get-Content $file.FullName -Raw -Encoding UTF8

  $mainMatch = [regex]::Match($oldPageRaw, '(?is)<main id="main"[^>]*>.*?</main>')
  if (-not $mainMatch.Success) {
    $skipped++
    continue
  }

  $pageTitle = Get-DocumentPageTitle -Html $oldPageRaw -FallbackTitle $fallbackTitle
  $legacyContent = ConvertTo-LinkPaths (ConvertTo-MigratedContentHtml $mainMatch.Value)

  $destDir = Join-Path (Join-Path $DestinationRoot $PagesRoot) $relativeDir
  $destFile = Join-Path $destDir "index.html"
  $prefix = Get-RootPrefix -RelativeDir $relativeDir -BaseDepth 1

  $navbarForPage = ConvertTo-ShellLinkPaths -Html $navbar -Prefix $prefix
  $footerForPage = ConvertTo-ShellLinkPaths -Html $footer -Prefix $prefix

  New-Item -Path $destDir -ItemType Directory -Force | Out-Null

  $outHtml = New-SubpageDocument -Template $templateRaw -PageTitle $pageTitle -RootPrefix $prefix -Navbar $navbarForPage -LegacyContent $legacyContent -Footer $footerForPage
  Set-Content -Path $destFile -Value $outHtml -Encoding UTF8
  $converted++
}

Write-Host "Converted pages: $converted"
Write-Host "Skipped pages : $skipped"
Write-Host "Mode          : $([string]::Format('{0}', $(if ($IncludeArchives) { 'all index.htm pages' } else { 'content-focused filter' })))"
