# Regenerates the workbooks in supabase/functions/excel-workbook-check/testdata/
# with a real, installed Microsoft Excel (desktop). The checker has to cope with
# what Excel actually writes, so these files are saved by Excel and committed
# unmodified; nothing here is used at run time.
#
#   powershell -NoProfile -File tool/software_learning/make_excel_fixtures.ps1
#
# Privacy: Excel records the author and the folder a workbook was saved in.
# The script saves through a temporary drive letter and asks Excel to remove
# personal information, so neither ends up in a committed file. Check with
# tool/software_learning/check_fixture_privacy.py before committing.
param(
  [string]$OutDir = (Join-Path $PSScriptRoot '..\..\supabase\functions\excel-workbook-check\testdata')
)

$ErrorActionPreference = 'Stop'
$OutDir = (New-Item -ItemType Directory -Force -Path $OutDir).FullName
$work = Join-Path ([System.IO.Path]::GetTempPath()) ('la-xlsx-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $work | Out-Null
$drive = $null
foreach ($letter in 'X', 'Y', 'W', 'V', 'U') {
  if (-not (Test-Path "${letter}:\")) { $drive = $letter; break }
}
if (-not $drive) { throw 'No free drive letter for the neutral save path.' }
& subst "${drive}:" $work | Out-Null

$xlWorkbookDefault = 51      # .xlsx
$xlMacroEnabled = 52         # .xlsm
$xlStrict = 61               # Strict Open XML .xlsx
$amounts = 20, 30, 40, 50, 60, 70, 80, 90
$rows = @(
  @('2026-01-05', 'Office supplies'), @('2026-01-06', 'Printing'),
  @('2026-01-07', 'Travel'), @('2026-01-08', 'Software'),
  @('2026-01-09', 'Shipping'), @('2026-01-10', 'Utilities'),
  @('2026-01-11', 'Equipment'), @('2026-01-12', 'Maintenance')
)

$excel = New-Object -ComObject Excel.Application
$excel.Visible = $false
$excel.DisplayAlerts = $false
$excel.SheetsInNewWorkbook = 1

function New-Budget {
  param([string]$SheetName = 'Budget', [switch]$AmountsAsText)
  $wb = $excel.Workbooks.Add()
  $ws = $wb.Worksheets.Item(1)
  $ws.Name = $SheetName
  $ws.Range('A1').Value2 = 'Date'
  $ws.Range('B1').Value2 = 'Category'
  $ws.Range('C1').Value2 = 'Amount'
  if ($AmountsAsText) { $ws.Range('C2:C9').NumberFormat = '@' }
  for ($i = 0; $i -lt 8; $i++) {
    $r = $i + 2
    $ws.Range("A$r").Value2 = $rows[$i][0]
    $ws.Range("B$r").Value2 = $rows[$i][1]
    if ($AmountsAsText) { $ws.Range("C$r").Value2 = [string]$amounts[$i] }
    else { $ws.Range("C$r").Value2 = [double]$amounts[$i] }
  }
  $ws.Range('B10').Value2 = 'Total'
  return $wb
}

function Save-Fixture {
  param($Workbook, [string]$Name, [int]$Format = $xlWorkbookDefault, [string]$Password)
  $Workbook.RemovePersonalInformation = $true
  $ext = if ($Format -eq $xlMacroEnabled) { '.xlsm' } else { '.xlsx' }
  $tmp = "${drive}:\$Name$ext"
  if ($Password) { $Workbook.SaveAs($tmp, $Format, $Password) }
  else { $Workbook.SaveAs($tmp, $Format) }
  $Workbook.Close($false)
  Copy-Item -Force $tmp (Join-Path $OutDir "$Name.xlsx")
}

try {
  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM(C2:C9)'
  Save-Fixture $wb 'excel_pass_sum_range'

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=C2+C3+C4+C5+C6+C7+C8+C9'
  Save-Fixture $wb 'excel_pass_addition'

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM($C$2:$C$5,C6:C9)'
  Save-Fixture $wb 'excel_pass_two_ranges'

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Value2 = 440
  Save-Fixture $wb 'excel_fail_typed_total'

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM(C2:C8)'
  Save-Fixture $wb 'excel_fail_short_range'

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM(C1:C9)'
  Save-Fixture $wb 'excel_fail_includes_heading'

  $wb = New-Budget -SheetName 'Sheet1'; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM(C2:C9)'
  Save-Fixture $wb 'excel_setup_sheet_not_renamed'

  $wb = New-Budget -AmountsAsText; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM(C2:C9)'
  Save-Fixture $wb 'excel_setup_amounts_as_text'

  $wb = New-Budget
  Save-Fixture $wb 'excel_setup_no_total'

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUBTOTAL(9,C2:C9)'
  Save-Fixture $wb 'excel_inconclusive_subtotal'

  # A realistic, decorated workbook: formats, widths, a table-like border, a
  # chart, a second sheet with notes and a frozen heading row.
  $wb = New-Budget; $ws = $wb.Worksheets.Item(1)
  $ws.Range('C10').Formula = '=SUM(C2:C9)'
  $ws.Range('A1:C1').Font.Bold = $true
  $ws.Range('C2:C10').NumberFormat = '$#,##0.00'
  $ws.Columns.Item('B').ColumnWidth = 22
  $ws.Range('A1:C10').Borders.LineStyle = 1
  $ws.Range('E1').Value2 = 'Checked'
  $ws.Range('E2').Formula = '=C10/8'
  $chart = $ws.Shapes.AddChart2(201, 51).Chart
  $chart.SetSourceData($ws.Range('B1:C9'))
  $notes = $wb.Worksheets.Add([Type]::Missing, $ws)
  $notes.Name = 'Notes'
  $notes.Range('A1').Value2 = 'Practice workbook'
  $ws.Activate()
  Save-Fixture $wb 'excel_pass_decorated'

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM(C2:C9)'
  Save-Fixture $wb 'excel_pass_strict_open_xml' $xlStrict

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM(C2:C9)'
  Save-Fixture $wb 'excel_rejected_macro_enabled_renamed' $xlMacroEnabled

  $wb = New-Budget; $wb.Worksheets.Item(1).Range('C10').Formula = '=SUM(C2:C9)'
  Save-Fixture $wb 'excel_rejected_password' $xlWorkbookDefault 'practice-only'

  # A total that reads another workbook.
  $other = $excel.Workbooks.Add()
  $other.Worksheets.Item(1).Range('A1').Value2 = 440
  $other.SaveAs("${drive}:\other.xlsx", $xlWorkbookDefault)
  $wb = New-Budget
  $wb.Worksheets.Item(1).Range('C10').Formula = "='${drive}:\[other.xlsx]Sheet1'!A1"
  $other.Close($false)
  Save-Fixture $wb 'excel_rejected_linked_workbook'
}
finally {
  $excel.Quit()
  [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($excel)
  & subst "${drive}:" /D | Out-Null
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
Get-ChildItem $OutDir -Filter 'excel_*.xlsx' | Select-Object Name, Length
