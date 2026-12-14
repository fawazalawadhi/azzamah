# ينقل ملفات covers و videos و audio و text_design من Supabase إلى R2
# على دفعات (20 ملف كل مرة). آمن تعيد تشغيله: الملف المنقول يتخطّاه.
#
# التشغيل من PowerShell داخل مجلد media-worker:
#   .\migrate.ps1 -Token "نفس كلمة MIGRATE_TOKEN"

param(
  [Parameter(Mandatory = $true)][string]$Token,
  [string]$Api = "https://media-api.azzamah.com"
)

$buckets = @("covers", "videos", "audio", "text_design")
$totalCopied = 0
$totalFailed = 0

foreach ($bucket in $buckets) {
  $prefixes = New-Object System.Collections.Queue
  $prefixes.Enqueue("")
  while ($prefixes.Count -gt 0) {
    $prefix = $prefixes.Dequeue()
    $offset = 0
    do {
      $uri = "$Api/migrate/$bucket" + "?offset=$offset&prefix=" + [uri]::EscapeDataString($prefix)
      $r = Invoke-RestMethod -Method Post -Uri $uri -Headers @{ "X-Migrate-Token" = $Token }
      $totalCopied += $r.copied
      $totalFailed += $r.failed.Count
      foreach ($f in $r.failed) { Write-Host "  فشل: $bucket/$($f.path) ($($f.status))" -ForegroundColor Yellow }
      foreach ($folder in $r.folders) { $prefixes.Enqueue($folder) }
      Write-Host "$bucket/$prefix  من $offset : نُقل $($r.copied) ، موجود $($r.alreadyThere)"
      $offset = $r.nextOffset
    } while (-not $r.done)
  }
}

Write-Host ""
Write-Host "خلص. المنقول: $totalCopied ، الفاشل: $totalFailed" -ForegroundColor Green
