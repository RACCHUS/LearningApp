<#
.SYNOPSIS
  Sets the ANTHROPIC_API_KEY secret for the managed-ai-generate Edge Function.

.DESCRIPTION
  The owner runs this. It asks for the key with hidden input, writes it to a
  temporary file only long enough for `supabase secrets set --env-file`, then
  deletes the file. The key is never shown, logged, put in shell history, or
  stored in the repository. Use it again to replace (rotate) the key.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\set_anthropic_secret.ps1
#>
param([string]$ProjectRef = 'xzvkdwebtbxlrxagtzlv')

$ErrorActionPreference = 'Stop'

if (-not (Get-Command supabase -ErrorAction SilentlyContinue)) {
  Write-Error 'The Supabase CLI is not on PATH. Nothing was set.'
  exit 1
}

$secure = Read-Host -AsSecureString 'Paste the Anthropic API key (hidden), then press Enter'
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
  $key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr).Trim()
} finally {
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
}

if ($key -notmatch '^sk-ant-[A-Za-z0-9_\-]+$') {
  $key = $null
  Write-Error "That doesn't look like an Anthropic API key (it should start with sk-ant-). Nothing was set."
  exit 1
}

$tmp = Join-Path $env:TEMP ('anthropic-' + [guid]::NewGuid().ToString('N') + '.env')
try {
  [IO.File]::WriteAllText($tmp, "ANTHROPIC_API_KEY=$key`n", (New-Object Text.UTF8Encoding $false))
  $key = $null
  supabase secrets set --env-file $tmp --project-ref $ProjectRef
  if ($LASTEXITCODE -ne 0) { throw 'supabase secrets set failed. Nothing was changed.' }
} finally {
  Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
  $key = $null
}

Write-Host ''
Write-Host 'Done. The secret is set (only its name is shown below):'
supabase secrets list --project-ref $ProjectRef | Select-String 'ANTHROPIC_API_KEY' |
  ForEach-Object { ($_.Line -split '\|')[0].Trim() }
