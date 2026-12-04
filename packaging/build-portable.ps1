<#
.SYNOPSIS
Gera o pacote portatil do CommitIA (commitia-<versao>-portable.zip) e o arquivo SHA256SUMS.

.DESCRIPTION
Conteudo do ZIP (sem pasta raiz):
  bin/commitia   script bash (LF)
  commitia.cmd   atalho para PowerShell/CMD (CRLF); acha bin\commitia ao lado
  install.ps1    instalador PowerShell (per-user, sem admin)
  README.txt     instrucoes curtas
  LICENSE

O ZIP e reprodutivel (datas fixas nas entradas), entao o mesmo codigo gera o mesmo SHA256.
SHA256SUMS usa o formato do sha256sum ("<hash>  <arquivo>", LF) e lista o ZIP e os
arquivos de -ExtraFiles que existirem (ex.: dist\commitia-setup.exe).

.EXAMPLE
.\packaging\build-portable.ps1 -OutDir dist -ExtraFiles dist\commitia-setup.exe
#>
[CmdletBinding()]
param(
    [string]$Version,
    [string]$OutDir = 'dist',
    [string[]]$ExtraFiles = @()
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$latin1 = [Text.Encoding]::GetEncoding(28591)

function Read-Bytes([string]$RelPath) {
    $p = Join-Path $repo $RelPath
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { throw "Arquivo nao encontrado: $RelPath" }
    return , [IO.File]::ReadAllBytes($p)
}

function ConvertTo-Eol([byte[]]$Bytes, [string]$Eol) {
    $text = $latin1.GetString($Bytes).Replace("`r`n", "`n")
    if ($Eol -eq 'CRLF') { $text = $text.Replace("`n", "`r`n") }
    return , $latin1.GetBytes($text)
}

function Get-Sha256Hex([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash([IO.File]::ReadAllBytes($Path)) | ForEach-Object { $_.ToString('x2') }) -join '') }
    finally { $sha.Dispose() }
}

$binLf = ConvertTo-Eol (Read-Bytes 'bin\commitia') 'LF'
if (-not $Version) {
    $m = [regex]::Match($latin1.GetString($binLf), '(?m)^VERSION="([^"]+)"')
    if (-not $m.Success) { throw 'Nao foi possivel ler VERSION de bin/commitia' }
    $Version = $m.Groups[1].Value
}

$installPs1 = Read-Bytes 'install.ps1'
if (($installPs1 | Where-Object { $_ -gt 127 }).Count -gt 0) {
    throw 'install.ps1 deve ser ASCII puro (o Windows PowerShell 5.1 le arquivos sem BOM como ANSI e o irm|iex nao tolera BOM).'
}

$readme = @"
CommitIA $Version - pacote portatil para Windows
==================================================

Requisito: Git para Windows (traz o Git Bash). https://git-scm.com/download/win
Nao precisa de administrador e nao executa nenhum .exe baixado.

USAR SEM INSTALAR
  Descompacte esta pasta e rode, no PowerShell ou no CMD:
      .\commitia.cmd --version
  Para usar o comando "commitia" de qualquer lugar, adicione esta pasta ao PATH.

INSTALAR PARA O USUARIO (copia para %LOCALAPPDATA%\commitia e ajusta o PATH)
      powershell -ExecutionPolicy Bypass -File .\install.ps1
  Opcoes: -DryRun (so mostra o que faria), -NoPath, -InstallDir <pasta>, -InstallGit, -Uninstall

SE O WINDOWS BLOQUEAR OS ARQUIVOS (ZIP baixado pelo navegador)
      Get-ChildItem -Recurse . | Unblock-File

CONFERIR A INTEGRIDADE
  Compare o SHA256 deste ZIP com o arquivo SHA256SUMS publicado na mesma release:
      Get-FileHash .\commitia-$Version-portable.zip -Algorithm SHA256

ATUALIZAR
  Baixe o ZIP novo e rode install.ps1 de novo (idempotente). O "commitia --update"
  tambem funciona quando o comando esta instalado via install.ps1.

DESINSTALAR
      powershell -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall

Projeto: https://github.com/chamizotec/commitia
"@
$readmeBytes = ConvertTo-Eol ([Text.Encoding]::ASCII.GetBytes($readme)) 'CRLF'

$entries = [ordered]@{
    'bin/commitia' = $binLf
    'commitia.cmd' = (ConvertTo-Eol (Read-Bytes 'installer\commitia.cmd') 'CRLF')
    'install.ps1'  = (ConvertTo-Eol $installPs1 'CRLF')
    'README.txt'   = $readmeBytes
    'LICENSE'      = (Read-Bytes 'LICENSE')
}

if (-not [IO.Path]::IsPathRooted($OutDir)) { $OutDir = Join-Path (Get-Location).Path $OutDir }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$zipName = "commitia-$Version-portable.zip"
$zipPath = Join-Path $OutDir $zipName
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }

Add-Type -AssemblyName System.IO.Compression
$fixedDate = New-Object DateTimeOffset (2020, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
$fs = [IO.File]::Open($zipPath, [IO.FileMode]::CreateNew)
try {
    $zip = New-Object IO.Compression.ZipArchive ($fs, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($name in $entries.Keys) {
            $entry = $zip.CreateEntry($name, [IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime = $fixedDate
            $s = $entry.Open()
            try { $s.Write($entries[$name], 0, $entries[$name].Length) } finally { $s.Dispose() }
        }
    } finally { $zip.Dispose() }
} finally { $fs.Dispose() }

$lines = New-Object System.Collections.Generic.List[string]
$lines.Add((Get-Sha256Hex $zipPath) + '  ' + $zipName)
foreach ($f in $ExtraFiles) {
    if (Test-Path -LiteralPath $f -PathType Leaf) {
        $full = (Resolve-Path -LiteralPath $f).ProviderPath
        $lines.Add((Get-Sha256Hex $full) + '  ' + (Split-Path $full -Leaf))
    } else {
        Write-Warning "ExtraFile nao encontrado (ignorado no SHA256SUMS): $f"
    }
}
$sumsPath = Join-Path $OutDir 'SHA256SUMS'
[IO.File]::WriteAllText($sumsPath, (($lines -join "`n") + "`n"), (New-Object Text.ASCIIEncoding))

Write-Host "Gerado: $zipPath"
Write-Host "Gerado: $sumsPath"
$lines | ForEach-Object { Write-Host "  $_" }
