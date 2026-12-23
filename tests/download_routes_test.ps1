# Run with Windows PowerShell 5.1; no DNS, production statistics or player files.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\tools\windows\update-runtime.ps1"
$payload = [byte[]]::new(350001)
[Random]::new(17).NextBytes($payload)
$requests = [Collections.Generic.List[string]]::new()
$progress = [Collections.Generic.List[long]]::new()
function Send-ReleaseProgress($Step,$Received,$Total) { $progress.Add($Received) }
function Start-ReleaseRange($Http,$Site,$Relative,$Start,$End,[switch]$Probe) {
    $requests.Add("$Site/$Start/$End/$Probe")
    if ($Probe -and $Site -eq 'download-hk') { throw 'offline' }
    if ($fault -eq 'pause' -and !$Probe) { [IO.File]::WriteAllText($PauseFile,'') }
    if ($fault -eq 'fail') { throw 'offline' }
    $message = [Net.Http.HttpRequestMessage]::new()
    $response = [Net.Http.HttpResponseMessage]::new([Net.HttpStatusCode]::PartialContent)
    $count = $End - $Start + 1
    $actual = $count
    if (!$Probe -and $Site -eq 'download-jp') { $actual = 51411 }
    if (!$Probe -and $Site -eq 'download-hk' -and $fault -eq 'range') { $Start = 0 }
    $response.Content = [Net.Http.ByteArrayContent]::new($payload,[int]$Start,[int]$actual)
    $response.Content.Headers.ContentLength = $count
    $response.Content.Headers.ContentRange = [Net.Http.Headers.ContentRangeHeaderValue]::new($Start,$End,$payload.Length)
    return @{ message=$message; task=[Threading.Tasks.Task]::FromResult($response) }
}

foreach ($fault in 'resume','range') {
    $requests.Clear()
    $transfer = @{done=0L;total=$payload.Length}
    $data = Read-ReleaseAsset 'win-13/client.zip' $payload.Length $transfer
    if ([Convert]::ToBase64String($data) -cne [Convert]::ToBase64String($payload)) { throw 'wrong bytes' }
    $expected = 'download-hk/0/131071/True,download-jp/0/131071/True,download-jp/0/350000/False,download-hk/51411/350000/False'
    if ($fault -eq 'range') { $expected += ',ygo/51411/350000/False' }
    if (($requests -join ',') -cne $expected) { throw "unexpected route sequence $requests" }
    Write-Output "PASS $fault - $requests"
}
$fault = 'fail'
$requests.Clear()
$failed = $false
try { Read-ReleaseAsset 'win-14/engine.zip' $payload.Length $transfer } catch { $failed = $true }
if (!$failed -or $requests.Count -ne 3) { throw 'retries not bounded or route not reused' }
foreach ($path in 'win-1/other.zip','../client.zip','https://example.com','win-2/client.zip?foo') {
    try { Read-ReleaseAsset $path 1 $transfer } catch { continue }
    throw 'invalid path accepted'
}
if ($requests.Count -ne 3) { throw 'unexpected network request' }
Write-Output 'PASS bounded fallback, route reuse and path validation'

# Stop during a read and simulate a fresh helper, retaining only the partial file.
$temp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temp)
$PauseFile = Join-Path $temp 'pause'
$file = Join-Path $temp 'payload.part'
try {
    $fault = 'pause'
    $paused = $false
    try {
        Read-ReleaseAsset 'win-14/client.zip' $payload.Length @{partial=$file;route='download-jp';done=0;total=$payload.Length}
    } catch [OperationCanceledException] { $paused = $true }
    if (!$paused -or (Get-Item $file).Length -ne 51411) { throw 'partial not saved on pause' }
    [IO.File]::Delete($PauseFile)
    $requests.Clear()
    $fault = 'resume'
    $fresh = @{partial=$file;route='download-hk';done=0;total=$payload.Length}
    $result = Read-ReleaseAsset 'win-14/client.zip' $payload.Length $fresh
    if (($requests -join ',') -cne 'download-hk/51411/350000/False' -or
        [Convert]::ToBase64String($result) -cne [Convert]::ToBase64String($payload)) { throw 'fresh helper did not resume' }
    $requests.Clear()
    $result = Read-ReleaseAsset 'win-14/client.zip' $payload.Length $fresh
    if ($requests.Count -or [Convert]::ToBase64String($result) -cne [Convert]::ToBase64String($payload)) {
        throw 'completed download not reused'
    }
    Write-Output 'PASS pause, persistent Range resume, complete file reuse'
} finally {
    [IO.File]::Delete($PauseFile)
    [IO.File]::Delete($file)
    [IO.Directory]::Delete($temp)
}
