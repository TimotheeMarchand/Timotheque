
<#
 ariane.ps1 — Client de la Timothèque
 Télécharge/valide/décompresse un asset défini dans codex.json (manifest).
 Exemples :
   .\ariane.ps1 -List
   .\ariane.ps1 -Id cleansweep.win -Latest -Verify -Unzip
   $env:PANTSU_TOKEN = "<TOKEN_GITHUB>"
   .\ariane.ps1 -Shortcut cs -IndexUrl "https://raw.githubusercontent.com/<toi>/Timotheque/main/codex.json" -AuthToken $env:PANTSU_TOKEN -AuthScheme token -Verify -Unzip -Open
#>

[CmdletBinding()]
param(
  [string]$Id,
  [string]$Version,
  [switch]$Latest,
  [string]$Shortcut,

  [string]$IndexPath,
  [string]$IndexUrl,

  [string]$OutDir = ".",
  [switch]$Unzip,
  [switch]$Verify,
  [switch]$Open,

  # Auth
  [string]$AuthToken,
  [ValidateSet("Bearer","token","Basic")]
  [string]$AuthScheme = "Bearer",
  [string]$AuthUser,
  [string]$AuthPass,
  [string[]]$ExtraHeader
)

$ErrorActionPreference = 'Stop'

function Write-Info($msg){ Write-Host $msg -ForegroundColor Cyan }
function Write-Warn($msg){ Write-Host $msg -ForegroundColor Yellow }
function Write-Err ($msg){ Write-Host $msg -ForegroundColor Red }

function Build-Headers {
  param(
    [string]$AuthToken, [string]$AuthScheme, [string]$AuthUser, [string]$AuthPass, [string[]]$ExtraHeader
  )
  $h = New-Object "System.Collections.Generic.Dictionary[String,String]"

  if($AuthUser -and $AuthPass){
    $raw = [System.Text.Encoding]::UTF8.GetBytes("$AuthUser`:$AuthPass")
    $b64 = [System.Convert]::ToBase64String($raw)
    $h["Authorization"] = "Basic $b64"
  } elseif($AuthToken){
    if($AuthScheme -eq "Basic"){
      Write-Warn "AuthScheme=Basic ignoré car aucun -AuthUser/-AuthPass fournis; utilisation de token."
    }
    $h["Authorization"] = "$AuthScheme $AuthToken"
    $h["Accept"] = "application/octet-stream"
  }

  foreach($eh in $ExtraHeader){
    if($eh -match "^\s*([^:]+)\s*:\s*(.+)$"){
      $name = $Matches[1]; $val = $Matches[2]
      $h[$name] = $val
    } else {
      Write-Warn "En-tête ignoré (format 'Name: Value' attendu): $eh"
    }
  }
  return $h
}

$CommonHeaders = Build-Headers -AuthToken $AuthToken -AuthScheme $AuthScheme -AuthUser $AuthUser -AuthPass $AuthPass -ExtraHeader $ExtraHeader

# Load codex
function Load-Codex {
  param([string]$IndexPath, [string]$IndexUrl, $Headers)

  if($IndexUrl){
    Write-Info "Fetching codex from URL: $IndexUrl"
    $tmp = New-TemporaryFile
    if($Headers.Count -gt 0){
      Invoke-WebRequest -UseBasicParsing -Headers $Headers -Uri $IndexUrl -OutFile $tmp
    } else {
      Invoke-WebRequest -UseBasicParsing -Uri $IndexUrl -OutFile $tmp
    }
    return (Get-Content $tmp -Raw | ConvertFrom-Json)
  }

  if(-not $IndexPath){
    $IndexPath = Join-Path -Path (Split-Path -Parent $MyInvocation.MyCommand.Path) -ChildPath 'codex.json'
  }
  if(-not (Test-Path $IndexPath)){ throw "Codex not found: $IndexPath" }
  return (Get-Content $IndexPath -Raw | ConvertFrom-Json)
}

function Normalize-Url([string]$u){
  if($u -match 'drive\.google\.com'){
    if($u -match '/file/d/([^/]+)/'){
      $id = $Matches[1]
      return "https://drive.google.com/uc?export=download&id=$id"
    }
    if($u -match 'id=([^&]+)'){
      $id = $Matches[1]
      return "https://drive.google.com/uc?export=download&id=$id"
    }
  }
  if($u -match 'dropbox\.com'){
    if($u -match '\?dl=0'){ return ($u -replace '\?dl=0','?dl=1') }
    if($u -notmatch '\?dl=1'){ return ($u + '?dl=1') }
  }
  return $u
}

function Select-Item($idx, $Id, $Version, $Latest){
  $items = @()
  if($Id){
    $items = $idx.items | Where-Object { $_.id -eq $Id }
  }
  if($items.Count -eq 0){ throw "Id not found: $Id" }

  if($Version){
    $sel = $items | Where-Object { $_.version -like "$Version*" } | Sort-Object version -Descending | Select-Object -First 1
    if(-not $sel){ throw "Version not found for $Id : $Version" }
    return $sel
  }
  if($Latest){
    return ($items | Sort-Object version -Descending | Select-Object -First 1)
  }
  return $items[0]
}

function Resolve-Shortcut($idx, $Shortcut){
  if(-not $Shortcut){ return $null }
  $map = $idx.shortcuts
  if(-not $map.$Shortcut){ throw "Unknown shortcut: $Shortcut" }
  $val = $map.$Shortcut
  if($val -match '@'){
    $parts = $val.Split('@',2)
    return @{ Id=$parts[0]; Version=$parts[1] }
  }
  return @{ Id=$val; Version=$null }
}

function Compute-Hash([string]$path){
  $sha = Get-FileHash -LiteralPath $path -Algorithm SHA256
  return $sha.Hash.ToLower()
}

$idx = Load-Codex -IndexPath $IndexPath -IndexUrl $IndexUrl -Headers $CommonHeaders

if($PSBoundParameters.ContainsKey('Shortcut') -and -not $Id){
  $r = Resolve-Shortcut -idx $idx -Shortcut $Shortcut
  $Id = $r.Id
  if(-not $Version -and $r.Version){ $Version = $r.Version }
  $Latest = $true
}

if(-not $Id -and -not $PSBoundParameters.ContainsKey('Shortcut')){
  Write-Info "Items in Timothèque:"
  $idx.items | Select-Object id, version, name, kind, size, url | Format-Table -AutoSize
  return
}

$item = Select-Item -idx $idx -Id $Id -Version $Version -Latest:$Latest
$u = Normalize-Url $item.url

# Prepare out path
$fn = Split-Path -Leaf $u
if(-not $fn){ $fn = "$($item.id)-$($item.version).$($item.kind)" }
$destDir = (Resolve-Path $OutDir).Path
New-Item -ItemType Directory -Path $destDir -Force | Out-Null
$dest = Join-Path -Path $destDir -ChildPath $fn

Write-Info "Downloading: $u"
Write-Info "To: $dest"

if($CommonHeaders.Count -gt 0){
  Invoke-WebRequest -UseBasicParsing -Headers $CommonHeaders -Uri $u -OutFile $dest
} else {
  Invoke-WebRequest -UseBasicParsing -Uri $u -OutFile $dest
}

if($Verify -or $item.sha256){
  try{
    $h = (Compute-Hash $dest)
    if($item.sha256){
      if($h -ne $item.sha256.ToLower()){
        Write-Err "SHA256 mismatch! expected=$($item.sha256) got=$h"
        exit 2
      } else {
        Write-Info "SHA256 OK: $h"
      }
    } else {
      Write-Warn "No expected hash in codex. Computed: $h"
    }
  } catch {
    Write-Warn "Hash compute failed: $($_.Exception.Message)"
  }
}

if($Unzip -and $dest.ToLower().EndsWith('.zip')){
  $out = Join-Path -Path $destDir -ChildPath ([System.IO.Path]::GetFileNameWithoutExtension($dest))
  Write-Info "Unzipping to: $out"
  Expand-Archive -LiteralPath $dest -DestinationPath $out -Force
}

if($Open){ Invoke-Item -LiteralPath $destDir }
