param(
  [int]$Port = 4173,
  [switch]$Check
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$PublicDir = Join-Path $Root "public"
$RemoteTimeoutSec = 8

if ($Check) {
  Write-Host "server.ps1 syntax ok"
  return
}

function Send-Json($Response, $Payload, [int]$Status = 200) {
  $json = $Payload | ConvertTo-Json -Depth 18
  $bytes = [Text.Encoding]::UTF8.GetBytes($json)
  $Response.StatusCode = $Status
  $Response.ContentType = "application/json; charset=utf-8"
  $Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $Response.Close()
}

function Send-Text($Response, [string]$Text, [int]$Status = 200, [string]$ContentType = "text/plain; charset=utf-8") {
  $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
  $Response.StatusCode = $Status
  $Response.ContentType = $ContentType
  $Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $Response.Close()
}

function Get-MimeType([string]$Path) {
  switch ([IO.Path]::GetExtension($Path).ToLowerInvariant()) {
    ".html" { "text/html; charset=utf-8"; break }
    ".css" { "text/css; charset=utf-8"; break }
    ".js" { "text/javascript; charset=utf-8"; break }
    ".json" { "application/json; charset=utf-8"; break }
    default { "application/octet-stream" }
  }
}

function Parse-Query([string]$Query) {
  $result = @{}
  if ([string]::IsNullOrWhiteSpace($Query)) { return $result }
  foreach ($part in $Query.TrimStart("?").Split("&")) {
    if ([string]::IsNullOrWhiteSpace($part)) { continue }
    $pair = $part.Split("=", 2)
    $key = [Uri]::UnescapeDataString($pair[0])
    $value = if ($pair.Count -gt 1) { [Uri]::UnescapeDataString($pair[1].Replace("+", " ")) } else { "" }
    $result[$key] = $value
  }
  return $result
}

function Write-HttpResponse($Stream, [byte[]]$Bytes, [int]$Status = 200, [string]$ContentType = "text/plain; charset=utf-8") {
  $reason = switch ($Status) {
    200 { "OK" }
    403 { "Forbidden" }
    404 { "Not Found" }
    500 { "Internal Server Error" }
    default { "OK" }
  }
  $header = "HTTP/1.1 $Status $reason`r`nContent-Type: $ContentType`r`nContent-Length: $($Bytes.Length)`r`nConnection: close`r`nAccess-Control-Allow-Origin: *`r`n`r`n"
  $headerBytes = [Text.Encoding]::ASCII.GetBytes($header)
  $Stream.Write($headerBytes, 0, $headerBytes.Length)
  $Stream.Write($Bytes, 0, $Bytes.Length)
}

function Write-HttpText($Stream, [string]$Text, [int]$Status = 200, [string]$ContentType = "text/plain; charset=utf-8") {
  Write-HttpResponse $Stream ([Text.Encoding]::UTF8.GetBytes($Text)) $Status $ContentType
}

function Write-HttpJson($Stream, $Payload, [int]$Status = 200) {
  $json = $Payload | ConvertTo-Json -Depth 18
  Write-HttpResponse $Stream ([Text.Encoding]::UTF8.GetBytes($json)) $Status "application/json; charset=utf-8"
}

function Normalize-Code([string]$Value) {
  $code = ($Value -replace "[^\d]", "")
  if ($code -notmatch "^\d{6}$") {
    throw "Invalid 6-digit code: $Value"
  }
  return $code
}

function Normalize-OptionalCode([string]$Value) {
  if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
  return Normalize-Code $Value
}

function To-SecId([string]$Code, [string]$Type) {
  if ($Type -eq "index") {
    if ($Code.StartsWith("000")) { return "1.$Code" }
    if ($Code.StartsWith("399")) { return "0.$Code" }
    if ($Code.StartsWith("899")) { return "0.$Code" }
  }
  if ($Code.StartsWith("6") -or $Code.StartsWith("5") -or $Code.StartsWith("9")) {
    return "1.$Code"
  }
  return "0.$Code"
}

function U {
  param([Parameter(ValueFromRemainingArguments = $true)][int[]]$Codes)
  return -join ($Codes | ForEach-Object { [char]$_ })
}

function New-EtfCandidate([string]$Code, [string]$Name, [object[]]$Keywords) {
  [pscustomobject]@{ code = $Code; name = $Name; keywords = $Keywords }
}

$EtfCatalog = @(
  New-EtfCandidate "512690" "Wine ETF" @((U 0x767D 0x9152), (U 0x9152), (U 0x8305 0x53F0), (U 0x98DF 0x54C1), (U 0x996E 0x6599), (U 0x6D88 0x8D39))
  New-EtfCandidate "512800" "Bank ETF" @((U 0x94F6 0x884C))
  New-EtfCandidate "512880" "Broker ETF" @((U 0x8BC1 0x5238), (U 0x5238 0x5546))
  New-EtfCandidate "512070" "Insurance ETF" @((U 0x4FDD 0x9669))
  New-EtfCandidate "512200" "Real Estate ETF" @((U 0x623F 0x5730 0x4EA7), (U 0x5730 0x4EA7))
  New-EtfCandidate "512170" "Healthcare ETF" @((U 0x533B 0x7597), (U 0x533B 0x836F), (U 0x836F), (U 0x751F 0x7269))
  New-EtfCandidate "512480" "Semiconductor ETF" @((U 0x534A 0x5BFC 0x4F53), (U 0x82AF 0x7247), (U 0x96C6 0x6210 0x7535 0x8DEF))
  New-EtfCandidate "515030" "New Energy Vehicle ETF" @((U 0x65B0 0x80FD 0x6E90), (U 0x6C7D 0x8F66), (U 0x7535 0x6C60), (U 0x9502 0x7535))
  New-EtfCandidate "515790" "Photovoltaic ETF" @((U 0x5149 0x4F0F), (U 0x592A 0x9633 0x80FD))
  New-EtfCandidate "512660" "Defense ETF" @((U 0x519B 0x5DE5), (U 0x56FD 0x9632), (U 0x822A 0x7A7A), (U 0x822A 0x5929))
  New-EtfCandidate "512980" "Media ETF" @((U 0x4F20 0x5A92), (U 0x6E38 0x620F), (U 0x5F71 0x89C6))
  New-EtfCandidate "512720" "Computer ETF" @((U 0x8BA1 0x7B97 0x673A), (U 0x8F6F 0x4EF6), (U 0x4EBA 0x5DE5 0x667A 0x80FD), (U 0x4FE1 0x521B))
  New-EtfCandidate "515880" "Communication ETF" @((U 0x901A 0x4FE1), (U 0x5149 0x901A 0x4FE1), (U 0x0035 0x0047))
  New-EtfCandidate "515260" "Electronics ETF" @((U 0x7535 0x5B50), (U 0x6D88 0x8D39 0x7535 0x5B50))
  New-EtfCandidate "515220" "Coal ETF" @((U 0x7164 0x70AD))
  New-EtfCandidate "515210" "Steel ETF" @((U 0x94A2 0x94C1))
  New-EtfCandidate "512400" "Nonferrous ETF" @((U 0x6709 0x8272), (U 0x7A00 0x571F), (U 0x91D1 0x5C5E))
  New-EtfCandidate "516020" "Chemical ETF" @((U 0x5316 0x5DE5), (U 0x57FA 0x7840 0x5316 0x5DE5))
  New-EtfCandidate "159745" "Building Materials ETF" @((U 0x5EFA 0x6750), (U 0x5EFA 0x7B51))
  New-EtfCandidate "159865" "Farming ETF" @((U 0x517B 0x6B96), (U 0x519C 0x4E1A), (U 0x755C 0x7267))
  New-EtfCandidate "159996" "Home Appliance ETF" @((U 0x5BB6 0x7535), (U 0x5BB6 0x7528 0x7535 0x5668))
  New-EtfCandidate "159766" "Tourism ETF" @((U 0x65C5 0x6E38), (U 0x9152 0x5E97), (U 0x666F 0x533A))
  New-EtfCandidate "516910" "Logistics ETF" @((U 0x7269 0x6D41), (U 0x5FEB 0x9012), (U 0x4ED3 0x50A8))
  New-EtfCandidate "510300" "CSI 300 ETF" @()
)

$SymbolEtfMap = @{
  "600519" = "512690"
  "000858" = "512690"
  "000568" = "512690"
  "600809" = "512690"
  "600036" = "512800"
  "601398" = "512800"
  "601939" = "512800"
  "601318" = "512070"
  "601601" = "512070"
  "600030" = "512880"
  "000776" = "512880"
  "300750" = "515030"
  "002594" = "515030"
  "601012" = "515790"
  "300274" = "515790"
  "688981" = "512480"
}

$BroadEtfCandidates = @(
  New-EtfCandidate "510300" "CSI 300 ETF" @()
  New-EtfCandidate "510500" "CSI 500 ETF" @()
  New-EtfCandidate "510050" "SSE 50 ETF" @()
  New-EtfCandidate "510880" "Dividend ETF" @()
  New-EtfCandidate "159915" "ChiNext ETF" @()
  New-EtfCandidate "588000" "STAR 50 ETF" @()
  New-EtfCandidate "159949" "ChiNext 50 ETF" @()
  New-EtfCandidate "159919" "CSI 300 ETF" @()
)

$RecommendUniverse = @(
  [pscustomobject]@{ code = "600519"; label = "Kweichow Moutai" }
  [pscustomobject]@{ code = "000858"; label = "Wuliangye" }
  [pscustomobject]@{ code = "300750"; label = "CATL" }
  [pscustomobject]@{ code = "002594"; label = "BYD" }
  [pscustomobject]@{ code = "601318"; label = "Ping An" }
  [pscustomobject]@{ code = "600036"; label = "CMB" }
  [pscustomobject]@{ code = "600030"; label = "CITIC Securities" }
  [pscustomobject]@{ code = "688981"; label = "SMIC" }
  [pscustomobject]@{ code = "601012"; label = "LONGi" }
  [pscustomobject]@{ code = "300274"; label = "Sungrow" }
  [pscustomobject]@{ code = "601398"; label = "ICBC" }
  [pscustomobject]@{ code = "000776"; label = "GF Securities" }
)

function Get-AutoIndex([string]$Code) {
  if ($Code.StartsWith("688")) {
    return [pscustomobject]@{ code = "000688"; name = "STAR 50"; reason = "STAR Market stock" }
  }
  if ($Code.StartsWith("300") -or $Code.StartsWith("301")) {
    return [pscustomobject]@{ code = "399006"; name = "ChiNext Index"; reason = "ChiNext stock" }
  }
  if ($Code.StartsWith("0") -or $Code.StartsWith("2") -or $Code.StartsWith("3")) {
    return [pscustomobject]@{ code = "399001"; name = "SZ Component"; reason = "Shenzhen stock" }
  }
  if ($Code.StartsWith("8") -or $Code.StartsWith("4")) {
    return [pscustomobject]@{ code = "899050"; name = "BSE 50"; reason = "Beijing Stock Exchange stock" }
  }
  return [pscustomobject]@{ code = "000001"; name = "SSE Composite"; reason = "Shanghai stock" }
}

function Get-QuoteText($Quote, [string]$Symbol) {
  $parts = New-Object System.Collections.Generic.List[string]
  $parts.Add($Symbol)
  foreach ($name in @("name", "industry", "area", "theme")) {
    if ($null -ne $Quote -and $Quote.PSObject.Properties.Name -contains $name -and -not [string]::IsNullOrWhiteSpace([string]$Quote.$name)) {
      $parts.Add([string]$Quote.$name)
    }
  }
  return ($parts.ToArray() -join " ")
}

function Resolve-AutoEtf($Quote, [string]$Symbol) {
  $text = Get-QuoteText $Quote $Symbol
  $verified = Find-VerifiedEtfForStock $Symbol $Quote
  if ($verified) {
    return $verified
  }

  if ($SymbolEtfMap.ContainsKey($Symbol)) {
    $mappedCode = $SymbolEtfMap[$Symbol]
    $mapped = $EtfCatalog | Where-Object { $_.code -eq $mappedCode } | Select-Object -First 1
    if ($mapped) {
      return [pscustomobject]@{
        code = $mapped.code
        name = $mapped.name
        confidence = "unverified"
        reason = "Holding verification unavailable; using built-in stock-to-ETF map."
        matchedKeyword = $Symbol
        sourceText = $text
        verified = $false
        holdingRank = $null
        holdingWeight = $null
        reportDate = $null
      }
    }
  }
  $best = $null
  $bestScore = 0
  $bestKeyword = ""

  foreach ($candidate in $EtfCatalog) {
    $score = 0
    $keywordHit = ""
    foreach ($keyword in $candidate.keywords) {
      if (-not [string]::IsNullOrWhiteSpace($keyword) -and $text.Contains($keyword)) {
        $score += $keyword.Length
        if ([string]::IsNullOrWhiteSpace($keywordHit)) { $keywordHit = $keyword }
      }
    }
    if ($score -gt $bestScore) {
      $best = $candidate
      $bestScore = $score
      $bestKeyword = $keywordHit
    }
  }

  if ($null -eq $best) {
    $fallback = $EtfCatalog | Where-Object { $_.code -eq "510300" } | Select-Object -First 1
    return [pscustomobject]@{
      code = $fallback.code
      name = $fallback.name
      confidence = "fallback-unverified"
      reason = "No verified ETF holding found; using broad CSI 300 ETF."
      matchedKeyword = ""
      sourceText = $text
      verified = $false
      holdingRank = $null
      holdingWeight = $null
      reportDate = $null
    }
  }

  return [pscustomobject]@{
    code = $best.code
    name = $best.name
    confidence = "unverified"
    reason = "Holding verification unavailable; using stock name or Eastmoney industry fields."
    matchedKeyword = $bestKeyword
    sourceText = $text
    verified = $false
    holdingRank = $null
    holdingWeight = $null
    reportDate = $null
  }
}

function Get-EtfByCode([string]$Code) {
  $all = @($EtfCatalog + $BroadEtfCandidates)
  $hit = $all | Where-Object { $_.code -eq $Code } | Select-Object -First 1
  if ($hit) { return $hit }
  return New-EtfCandidate $Code "ETF $Code" @()
}

function Get-VerifiedCandidateList([string]$Symbol, $Quote) {
  $list = New-Object System.Collections.Generic.List[object]
  $seen = @{}

  function Add-Candidate($Candidate) {
    if ($null -eq $Candidate) { return }
    if ($seen.ContainsKey($Candidate.code)) { return }
    $seen[$Candidate.code] = $true
    $list.Add($Candidate)
  }

  if ($SymbolEtfMap.ContainsKey($Symbol)) {
    Add-Candidate (Get-EtfByCode $SymbolEtfMap[$Symbol])
  }

  $text = Get-QuoteText $Quote $Symbol
  foreach ($candidate in $EtfCatalog) {
    foreach ($keyword in $candidate.keywords) {
      if (-not [string]::IsNullOrWhiteSpace($keyword) -and $text.Contains($keyword)) {
        Add-Candidate $candidate
        break
      }
    }
  }

  foreach ($candidate in $BroadEtfCandidates) {
    Add-Candidate $candidate
  }
  foreach ($candidate in $EtfCatalog) {
    Add-Candidate $candidate
  }

  return $list.ToArray()
}

function Test-EtfHolding([string]$EtfCode, [string]$StockCode, [string]$EtfName) {
  $url = "https://fundf10.eastmoney.com/FundArchivesDatas.aspx?type=jjcc&code=$EtfCode&topline=200&year=&month="
  $headers = @{
    "accept" = "text/html,*/*"
    "referer" = "https://fund.eastmoney.com/$EtfCode.html"
    "user-agent" = "Mozilla/5.0 AShareTrendJudge/1.0"
  }
  $response = Invoke-WebRequest -Uri $url -Headers $headers -UseBasicParsing -TimeoutSec $RemoteTimeoutSec
  $content = $response.Content
  if (-not $content.Contains($StockCode)) { return $null }

  $reportDate = ""
  $dateMatch = [regex]::Match($content, "<font class='px12'>([^<]+)</font>")
  if ($dateMatch.Success) { $reportDate = $dateMatch.Groups[1].Value }

  $rowMatch = [regex]::Match($content, "<tr>.*?$StockCode.*?</tr>")
  $row = if ($rowMatch.Success) { $rowMatch.Value } else { "" }
  $rank = $null
  $stockName = ""
  $weight = $null
  $shares = $null
  $marketValue = $null

  $rankMatch = [regex]::Match($row, "<tr><td>(\d+)</td><td><a[^>]*>$StockCode</a></td><td[^>]*><a[^>]*>([^<]+)</a>")
  if ($rankMatch.Success) {
    $rank = [int]$rankMatch.Groups[1].Value
    $stockName = $rankMatch.Groups[2].Value
  }

  $clean = [regex]::Replace($row, "<[^>]+>", "|")
  $clean = [regex]::Replace($clean, "\|+", "|")
  $fields = @($clean.Trim("|").Split("|") | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
  $percent = $fields | Where-Object { $_ -match "^\d+(\.\d+)?%$" } | Select-Object -Last 1
  if ($percent) { $weight = To-Number ($percent -replace "%", "") }

  $numbers = @($fields | Where-Object { $_ -match "^[\d,]+(\.\d+)?$" })
  if ($numbers.Count -ge 2) {
    $shares = To-Number (($numbers[$numbers.Count - 2]) -replace ",", "")
    $marketValue = To-Number (($numbers[$numbers.Count - 1]) -replace ",", "")
  }

  return [pscustomobject]@{
    code = $EtfCode
    name = $EtfName
    confidence = "verified"
    reason = "Verified by Eastmoney fund holding detail."
    matchedKeyword = $StockCode
    sourceText = $StockCode
    verified = $true
    holdingRank = $rank
    holdingStockName = $stockName
    holdingWeight = $weight
    holdingShares = $shares
    holdingMarketValue = $marketValue
    reportDate = $reportDate
  }
}

function Find-VerifiedEtfForStock([string]$Symbol, $Quote) {
  $candidates = Get-VerifiedCandidateList $Symbol $Quote
  $matches = New-Object System.Collections.Generic.List[object]

  foreach ($candidate in $candidates) {
    try {
      $holding = Test-EtfHolding $candidate.code $Symbol $candidate.name
      if ($holding) { $matches.Add($holding) }
    } catch {
      continue
    }
    if ($matches.Count -ge 8) { break }
  }

  if ($matches.Count -eq 0) { return $null }

  return @($matches.ToArray() | Sort-Object `
    @{ Expression = { if ($null -ne $_.holdingWeight) { -[double]$_.holdingWeight } else { 0 } } }, `
    @{ Expression = { if ($null -ne $_.holdingRank) { [int]$_.holdingRank } else { 999 } } } `
  )[0]
}

function New-Selection($EtfCode, $AutoEtf, $IndexCode, $AutoIndex, $RequestedEtf, $RequestedIndex) {
  $indexReason = if ($RequestedIndex) { "Manual override" } else { $AutoIndex.reason }
  return [pscustomobject]@{
    etf = [pscustomobject]@{
      code = $EtfCode
      name = $AutoEtf.name
      confidence = $AutoEtf.confidence
      reason = $AutoEtf.reason
      matchedKeyword = $AutoEtf.matchedKeyword
      sourceText = $AutoEtf.sourceText
      overridden = [bool]$RequestedEtf
    }
    index = [pscustomobject]@{
      code = $IndexCode
      name = $AutoIndex.name
      reason = $indexReason
      overridden = [bool]$RequestedIndex
    }
  }
}

function Invoke-Json([string]$Url) {
  $headers = @{
    "accept" = "application/json,text/plain,*/*"
    "referer" = "https://quote.eastmoney.com/"
    "user-agent" = "Mozilla/5.0 AShareTrendJudge/1.0"
  }
  return Invoke-RestMethod -Uri $Url -Headers $headers -TimeoutSec $RemoteTimeoutSec
}

function To-Number($Value) {
  $number = 0.0
  if ([double]::TryParse([string]$Value, [Globalization.NumberStyles]::Any, [Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
    return $number
  }
  return [double]::NaN
}

function Round-Value($Value, [int]$Digits = 2) {
  if ($null -eq $Value -or [double]::IsNaN([double]$Value) -or [double]::IsInfinity([double]$Value)) {
    return $null
  }
  return [Math]::Round([double]$Value, $Digits)
}

function Sum-Values($Values) {
  $sum = 0.0
  foreach ($value in $Values) {
    if ($null -ne $value -and -not [double]::IsNaN([double]$value)) {
      $sum += [double]$value
    }
  }
  return $sum
}

function Avg-Values($Values) {
  $sum = 0.0
  $count = 0
  foreach ($value in $Values) {
    if ($null -ne $value -and -not [double]::IsNaN([double]$value)) {
      $sum += [double]$value
      $count += 1
    }
  }
  if ($count -eq 0) { return [double]::NaN }
  return $sum / $count
}

function Max-Values($Values) {
  $max = [double]::NegativeInfinity
  foreach ($value in $Values) {
    if ($null -ne $value -and -not [double]::IsNaN([double]$value) -and [double]$value -gt $max) {
      $max = [double]$value
    }
  }
  return $max
}

function Slice($Array, [int]$Start, [int]$EndExclusive) {
  $count = $Array.Count
  if ($Start -lt 0) { $Start = [Math]::Max(0, $count + $Start) }
  if ($EndExclusive -lt 0) { $EndExclusive = [Math]::Max(0, $count + $EndExclusive) }
  $Start = [Math]::Min([Math]::Max(0, $Start), $count)
  $EndExclusive = [Math]::Min([Math]::Max(0, $EndExclusive), $count)
  if ($EndExclusive -le $Start) { return @() }
  return @($Array[$Start..($EndExclusive - 1)])
}

function Get-Prop($Rows, [string]$Name) {
  $values = New-Object System.Collections.Generic.List[double]
  foreach ($row in $Rows) {
    $values.Add([double]$row.$Name)
  }
  return $values.ToArray()
}

function Get-Klines([string]$SecId) {
  $fields1 = [uri]::EscapeDataString("f1,f2,f3,f4,f5,f6,f7,f8")
  $fields2 = [uri]::EscapeDataString("f51,f52,f53,f54,f55,f56,f57,f58,f59,f60,f61")
  $url = "https://push2his.eastmoney.com/api/qt/stock/kline/get?secid=$SecId&klt=101&fqt=1&lmt=180&end=20500101&iscca=1&fields1=$fields1&fields2=$fields2"
  $json = Invoke-Json $url
  $klines = @($json.data.klines)
  if ($klines.Count -lt 65) { throw "Not enough daily bars: $SecId" }

  $rows = foreach ($line in $klines) {
    $f = ([string]$line).Split(",")
    [pscustomobject]@{
      date = $f[0]
      open = To-Number $f[1]
      close = To-Number $f[2]
      high = To-Number $f[3]
      low = To-Number $f[4]
      volume = To-Number $f[5]
      amount = To-Number $f[6]
      amplitude = To-Number $f[7]
      pctChange = To-Number $f[8]
      change = To-Number $f[9]
      turnover = To-Number $f[10]
    }
  }
  return @($rows | Where-Object { -not [double]::IsNaN([double]$_.close) })
}

function Get-Scaled($Value, $Scale) {
  $number = To-Number $Value
  $divisor = To-Number $Scale
  if ([double]::IsNaN($number)) { return $null }
  if ([double]::IsNaN($divisor) -or $divisor -eq 0) { $divisor = 100 }
  return $number / $divisor
}

function Get-Quote([string]$SecId, [string]$FallbackCode) {
  $fields = [uri]::EscapeDataString("f43,f57,f58,f169,f170,f46,f44,f45,f47,f48,f60,f116,f117,f127,f128,f129,f140,f141,f152,f167,f168")
  $url = "https://push2.eastmoney.com/api/qt/stock/get?secid=$SecId&fields=$fields"
  $json = Invoke-Json $url
  $data = $json.data
  if ($null -eq $data) { throw "Empty quote: $SecId" }
  [pscustomobject]@{
    code = if ($data.f57) { $data.f57 } else { $FallbackCode }
    name = if ($data.f58) { $data.f58 } else { $FallbackCode }
    price = Get-Scaled $data.f43 $data.f152
    change = Get-Scaled $data.f169 $data.f152
    pctChange = Get-Scaled $data.f170 $data.f152
    open = Get-Scaled $data.f46 $data.f152
    high = Get-Scaled $data.f44 $data.f152
    low = Get-Scaled $data.f45 $data.f152
    prevClose = Get-Scaled $data.f60 $data.f152
    volume = To-Number $data.f47
    amount = To-Number $data.f48
    industry = if ($data.f127) { [string]$data.f127 } else { "" }
    area = if ($data.f128) { [string]$data.f128 } else { "" }
    theme = if ($data.f129) { [string]$data.f129 } else { "" }
    volumeRatio = Get-Scaled $data.f167 $data.f152
    turnover = Get-Scaled $data.f168 $data.f152
  }
}

function Get-FundFlow([string]$SecId) {
  $fields1 = [uri]::EscapeDataString("f1,f2,f3,f7")
  $fields2 = [uri]::EscapeDataString("f51,f52,f53,f54,f55,f56,f57,f58,f59,f60,f61,f62,f63")
  $url = "https://push2his.eastmoney.com/api/qt/stock/fflow/daykline/get?lmt=100&klt=101&secid=$SecId&fields1=$fields1&fields2=$fields2"
  $json = Invoke-Json $url
  $klines = @($json.data.klines)
  if ($klines.Count -lt 20) { throw "Not enough fund-flow rows" }
  $rows = foreach ($line in $klines) {
    $f = ([string]$line).Split(",")
    [pscustomobject]@{
      date = $f[0]
      mainNet = To-Number $f[1]
      smallNet = To-Number $f[5]
    }
  }
  $latest20 = Slice $rows -20 $rows.Count
  [pscustomobject]@{
    source = "eastmoney-fund-flow"
    latest = $rows[$rows.Count - 1]
    net20 = Sum-Values (Get-Prop $latest20 "mainNet")
    positiveDays20 = @($latest20 | Where-Object { $_.mainNet -gt 0 }).Count
    rows = $rows
  }
}

function Get-InferredFlow($Rows) {
  $sliceRows = Slice $Rows -100 $Rows.Count
  $flowRows = foreach ($row in $sliceRows) {
    $direction = if ($row.pctChange -ge 0) { 1 } else { -1 }
    [pscustomobject]@{
      date = $row.date
      mainNet = $direction * $row.amount * 0.12
    }
  }
  $latest20 = Slice $flowRows -20 $flowRows.Count
  [pscustomobject]@{
    source = "price-volume-proxy"
    latest = $flowRows[$flowRows.Count - 1]
    net20 = Sum-Values (Get-Prop $latest20 "mainNet")
    positiveDays20 = @($latest20 | Where-Object { $_.mainNet -gt 0 }).Count
    rows = $flowRows
  }
}

function Get-RollingAverage($Values, [int]$Period) {
  $out = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt $Values.Count; $i += 1) {
    if ($i + 1 -lt $Period) {
      $out.Add([double]::NaN)
    } else {
      $out.Add((Avg-Values (Slice $Values ($i + 1 - $Period) ($i + 1))))
    }
  }
  return $out.ToArray()
}

function Get-EMA($Values, [int]$Period) {
  $alpha = 2 / ($Period + 1)
  $out = New-Object System.Collections.Generic.List[double]
  $previous = [double]$Values[0]
  for ($i = 0; $i -lt $Values.Count; $i += 1) {
    $value = [double]$Values[$i]
    if ($i -eq 0) { $previous = $value } else { $previous = $value * $alpha + $previous * (1 - $alpha) }
    $out.Add($previous)
  }
  return $out.ToArray()
}

function Get-RSI($Closes, [int]$Period = 14) {
  $out = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt $Closes.Count; $i += 1) { $out.Add([double]::NaN) }
  $gain = 0.0
  $loss = 0.0
  for ($i = 1; $i -le $Period; $i += 1) {
    $diff = [double]$Closes[$i] - [double]$Closes[$i - 1]
    $gain += [Math]::Max($diff, 0)
    $loss += [Math]::Max(-$diff, 0)
  }
  $gain /= $Period
  $loss /= $Period
  $out[$Period] = if ($loss -eq 0) { 100 } else { 100 - 100 / (1 + $gain / $loss) }
  for ($i = $Period + 1; $i -lt $Closes.Count; $i += 1) {
    $diff = [double]$Closes[$i] - [double]$Closes[$i - 1]
    $gain = ($gain * ($Period - 1) + [Math]::Max($diff, 0)) / $Period
    $loss = ($loss * ($Period - 1) + [Math]::Max(-$diff, 0)) / $Period
    $out[$i] = if ($loss -eq 0) { 100 } else { 100 - 100 / (1 + $gain / $loss) }
  }
  return $out.ToArray()
}

function Get-MACD($Closes) {
  $fast = Get-EMA $Closes 12
  $slow = Get-EMA $Closes 26
  $dif = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt $Closes.Count; $i += 1) { $dif.Add([double]$fast[$i] - [double]$slow[$i]) }
  $dea = Get-EMA $dif.ToArray() 9
  $macd = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt $Closes.Count; $i += 1) { $macd.Add(([double]$dif[$i] - [double]$dea[$i]) * 2) }
  [pscustomobject]@{ dif = $dif.ToArray(); dea = $dea; macd = $macd.ToArray() }
}

function Get-OBV($Rows) {
  $out = New-Object System.Collections.Generic.List[double]
  $out.Add(0)
  for ($i = 1; $i -lt $Rows.Count; $i += 1) {
    $direction = [Math]::Sign([double]$Rows[$i].close - [double]$Rows[$i - 1].close)
    $out.Add([double]$out[$out.Count - 1] + $direction * [double]$Rows[$i].volume)
  }
  return $out.ToArray()
}

function Get-Wilder($Values, [int]$Period = 14) {
  $out = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt $Values.Count; $i += 1) { $out.Add([double]::NaN) }
  $seed = Sum-Values (Slice $Values 1 ($Period + 1))
  $out[$Period] = $seed / $Period
  for ($i = $Period + 1; $i -lt $Values.Count; $i += 1) {
    $seed = $seed - $seed / $Period + [double]$Values[$i]
    $out[$i] = $seed / $Period
  }
  return $out.ToArray()
}

function Get-ADX($Rows, [int]$Period = 14) {
  $tr = New-Object System.Collections.Generic.List[double]
  $plusDm = New-Object System.Collections.Generic.List[double]
  $minusDm = New-Object System.Collections.Generic.List[double]
  $tr.Add(0); $plusDm.Add(0); $minusDm.Add(0)
  for ($i = 1; $i -lt $Rows.Count; $i += 1) {
    $current = $Rows[$i]
    $prev = $Rows[$i - 1]
    $upMove = [double]$current.high - [double]$prev.high
    $downMove = [double]$prev.low - [double]$current.low
    $tr.Add([Math]::Max([double]$current.high - [double]$current.low, [Math]::Max([Math]::Abs([double]$current.high - [double]$prev.close), [Math]::Abs([double]$current.low - [double]$prev.close))))
    $plusDm.Add($(if ($upMove -gt $downMove -and $upMove -gt 0) { $upMove } else { 0 }))
    $minusDm.Add($(if ($downMove -gt $upMove -and $downMove -gt 0) { $downMove } else { 0 }))
  }
  $atr = Get-Wilder $tr.ToArray() $Period
  $plus = Get-Wilder $plusDm.ToArray() $Period
  $minus = Get-Wilder $minusDm.ToArray() $Period
  $dx = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt $Rows.Count; $i += 1) {
    if ([double]::IsNaN([double]$atr[$i]) -or [double]$atr[$i] -eq 0) {
      $dx.Add(0)
    } else {
      $plusDi = 100 * [double]$plus[$i] / [double]$atr[$i]
      $minusDi = 100 * [double]$minus[$i] / [double]$atr[$i]
      $dx.Add(100 * [Math]::Abs($plusDi - $minusDi) / [Math]::Max($plusDi + $minusDi, 0.000001))
    }
  }
  return Get-Wilder $dx.ToArray() $Period
}

function Get-Summary($Rows) {
  $closes = Get-Prop $Rows "close"
  $latest = $Rows[$Rows.Count - 1]
  $ma20 = Avg-Values (Slice $closes -20 $closes.Count)
  $ma60Values = Get-RollingAverage $closes 60
  $ma60 = $ma60Values[$ma60Values.Count - 1]
  $prevMa60 = $ma60Values[$ma60Values.Count - 6]
  [pscustomobject]@{
    date = $latest.date
    close = $latest.close
    ma20 = $ma20
    ma60 = $ma60
    ma60Slope = $ma60 - $prevMa60
    amount = $latest.amount
    pctChange = $latest.pctChange
  }
}

function Get-QuoteFromSeries([string]$Code, [string]$Name, $Rows) {
  $latest = $Rows[$Rows.Count - 1]
  $previous = $Rows[$Rows.Count - 2]
  $prevVolumes = Get-Prop (Slice $Rows -6 -1) "volume"
  [pscustomobject]@{
    code = $Code
    name = $Name
    price = $latest.close
    change = $latest.close - $previous.close
    pctChange = ($latest.close - $previous.close) / $previous.close * 100
    open = $latest.open
    high = $latest.high
    low = $latest.low
    prevClose = $previous.close
    volume = $latest.volume
    amount = $latest.amount
    volumeRatio = $latest.volume / (Avg-Values $prevVolumes)
    turnover = $latest.turnover
  }
}

function New-DemoSeries([string]$StartDate, [double]$Base, [double]$Volatility, [double]$Drift, [double]$BaseAmount) {
  $rows = New-Object System.Collections.Generic.List[object]
  $start = [DateTime]::Parse($StartDate)
  $close = $Base
  $i = 0
  while ($rows.Count -lt 180) {
    $date = $start.AddDays($i)
    $i += 1
    if ($date.DayOfWeek -eq "Saturday" -or $date.DayOfWeek -eq "Sunday") { continue }
    $n = $rows.Count
    $wave = [Math]::Sin($n / 8) * $Volatility + [Math]::Cos($n / 17) * $Volatility * 0.55
    $impulse = if ($n -gt 120) { $Volatility * 0.45 } else { 0 }
    $next = [Math]::Max($close * $Drift + $wave + $impulse, 0.01)
    $open = $close + $wave * 0.35
    $high = [Math]::Max($open, $next) + $Volatility * 0.8
    $low = [Math]::Min($open, $next) - $Volatility * 0.75
    $volume = [Math]::Round(80000 + $n * 950 + [Math]::Abs($wave) * 12000)
    $amount = $BaseAmount * (1 + [Math]::Sin($n / 9) * 0.28 + $n / 550)
    $previous = $close
    $close = $next
    $rows.Add([pscustomobject]@{
      date = $date.ToString("yyyy-MM-dd")
      open = Round-Value $open
      close = Round-Value $close
      high = Round-Value $high
      low = Round-Value ([Math]::Max($low, 0.01))
      volume = $volume
      amount = [Math]::Round($amount)
      amplitude = Round-Value (($high - $low) / $previous * 100)
      pctChange = Round-Value (($close - $previous) / $previous * 100)
      change = Round-Value ($close - $previous)
      turnover = Round-Value (1.2 + [Math]::Sin($n / 11) * 0.4)
    })
  }
  return $rows.ToArray()
}

function New-DemoFlows($Rows) {
  $sliceRows = Slice $Rows -100 $Rows.Count
  $flowRows = New-Object System.Collections.Generic.List[object]
  for ($i = 0; $i -lt $sliceRows.Count; $i += 1) {
    $direction = if ($i -gt 58) { 1 } else { -1 }
    $flowRows.Add([pscustomobject]@{
      date = $sliceRows[$i].date
      mainNet = $direction * $sliceRows[$i].amount * (0.05 + $i / 2500)
    })
  }
  $latest20 = Slice $flowRows -20 $flowRows.Count
  [pscustomobject]@{
    source = "demo-flow"
    latest = $flowRows[$flowRows.Count - 1]
    net20 = Sum-Values (Get-Prop $latest20 "mainNet")
    positiveDays20 = @($latest20 | Where-Object { $_.mainNet -gt 0 }).Count
    rows = $flowRows.ToArray()
  }
}

$DemoStock = New-DemoSeries "2026-01-02" 145 0.68 1.03 98000000
$DemoEtf = New-DemoSeries "2026-01-02" 1.28 0.012 1.01 640000000
$DemoIndex = New-DemoSeries "2026-01-02" 3180 7.5 1.006 410000000000

function Get-Indicators($StockRows, $EtfRows, $IndexRows, $Flows) {
  $stock = Get-Summary $StockRows
  $etf = Get-Summary $EtfRows
  $index = Get-Summary $IndexRows
  $stockCloses = Get-Prop $StockRows "close"
  $stockRsi = Get-RSI $stockCloses 14
  $stockMacd = Get-MACD $stockCloses
  $stockObv = Get-OBV $StockRows
  $stockAdx = Get-ADX $StockRows
  $today = $StockRows[$StockRows.Count - 1]
  $yesterday = $StockRows[$StockRows.Count - 2]
  $platformHigh = Max-Values (Get-Prop (Slice $StockRows -21 -1) "high")
  $previousObvHigh = Max-Values (Slice $stockObv -61 -1)
  $etfAmount5 = Avg-Values (Get-Prop (Slice $EtfRows -5 $EtfRows.Count) "amount")
  $etfAmount20 = Avg-Values (Get-Prop (Slice $EtfRows -20 $EtfRows.Count) "amount")
  $stockAmount5 = Avg-Values (Get-Prop (Slice $StockRows -5 $StockRows.Count) "amount")
  $stockAmount20 = Avg-Values (Get-Prop (Slice $StockRows -20 $StockRows.Count) "amount")
  $indexSlope20 = [double](Get-Prop $IndexRows "close")[-1] - [double](Get-Prop $IndexRows "close")[-20]
  $etfCloses = Get-Prop $EtfRows "close"
  $etfMa20 = Avg-Values (Slice $etfCloses -20 $etfCloses.Count)
  $latestEtf = $EtfRows[$EtfRows.Count - 1]
  $etfPremiumRisk = $latestEtf.close -gt $etfMa20 * 1.12 -and $latestEtf.pctChange -gt 5 -and ($latestEtf.amount / [Math]::Max($etfAmount20, 1)) -gt 1.8
  $net20 = if ($null -ne $Flows.net20) { [double]$Flows.net20 } else { 0 }
  $positiveDays20 = if ($null -ne $Flows.positiveDays20) { [int]$Flows.positiveDays20 } else { 0 }
  $etfFlowStrong = $net20 -gt 0 -and $positiveDays20 -ge 10
  $etfFlowWeak = $net20 -lt 0 -or $positiveDays20 -le 8

  [pscustomobject]@{
    indexAboveMa60 = $index.close -gt $index.ma60
    indexStrong = $index.close -gt $index.ma60 -and $indexSlope20 -gt 0
    indexClose = Round-Value $index.close
    indexMa60 = Round-Value $index.ma60
    stockClose = Round-Value $stock.close
    stockMa20 = Round-Value $stock.ma20
    stockMa60 = Round-Value $stock.ma60
    stockMa60Rising = $stock.ma60Slope -gt 0
    stockAboveMa20 = $stock.close -gt $stock.ma20
    stockAboveMa60 = $stock.close -gt $stock.ma60
    etfClose = Round-Value $etf.close
    etfMa20 = Round-Value $etf.ma20
    etfAmountRatio = Round-Value ($etfAmount5 / [Math]::Max($etfAmount20, 1)) 2
    etfFlowNet20 = Round-Value $net20
    etfFlowPositiveDays20 = $positiveDays20
    etfFlowSource = $Flows.source
    etfFlowStrong = $etfFlowStrong
    etfFlowWeak = $etfFlowWeak
    latestFlow = Round-Value $Flows.latest.mainNet
    platformBreakout = $today.close -gt $platformHigh -and $today.amount -gt $stockAmount20 * 1.15
    platformHigh = Round-Value $platformHigh
    obvNewHigh = $stockObv[$stockObv.Count - 1] -gt $previousObvHigh
    macdAboveZero = $stockMacd.macd[$stockMacd.macd.Count - 1] -gt 0 -and $stockMacd.dif[$stockMacd.dif.Count - 1] -gt 0
    macdHistogram = Round-Value $stockMacd.macd[$stockMacd.macd.Count - 1] 3
    rsi14 = Round-Value $stockRsi[$stockRsi.Count - 1] 1
    adx14 = Round-Value $stockAdx[$stockAdx.Count - 1] 1
    stockAmountRatio = Round-Value ($stockAmount5 / [Math]::Max($stockAmount20, 1)) 2
    stockVolumeBurst = $today.amount -gt $stockAmount20 * 2.2
    cannotContinueAfterBurst = $yesterday.amount -gt $stockAmount20 * 2.2 -and $today.close -le $yesterday.close * 1.01
    etfPremiumRisk = $etfPremiumRisk
    latestDate = $today.date
  }
}

function New-Rule([string]$Id, [string]$Title, [string]$Goal, [double]$Weight, [bool]$Risk, $Checks) {
  $hits = @($Checks | Where-Object { $_.pass }).Count
  $raw = $hits / [double]$Checks.Count
  $score = if ($Risk) { -$Weight * $raw } else { $Weight * $raw }
  $status = if ($Risk) {
    if ($raw -ge 0.67) { "High risk" } elseif ($raw -gt 0) { "Risk on" } else { "Not triggered" }
  } else {
    if ($raw -ge 0.75) { "Strong match" } elseif ($raw -ge 0.5) { "Partial match" } else { "Weak" }
  }
  [pscustomobject]@{
    id = $Id
    title = $Title
    goal = $Goal
    weight = $Weight
    risk = $Risk
    hits = $hits
    total = $Checks.Count
    score = Round-Value $score 1
    status = $status
    checks = $Checks
  }
}

function Get-Rules($Indicators) {
  @(
    New-Rule "midTrend" "Mid-trend stock" "Index above MA60 + ETF 20-day inflow + stock MA60 rising" 24 $false @(
      [pscustomobject]@{ label = "Index above MA60"; pass = [bool]$Indicators.indexAboveMa60 },
      [pscustomobject]@{ label = "ETF 20-day flow positive"; pass = [bool]$Indicators.etfFlowStrong },
      [pscustomobject]@{ label = "Stock MA60 rising"; pass = [bool]$Indicators.stockMa60Rising },
      [pscustomobject]@{ label = "Stock above MA60"; pass = [bool]$Indicators.stockAboveMa60 }
    )
    New-Rule "mainWave" "Main wave" "ETF amount expansion + platform breakout + OBV new high + MACD above zero" 28 $false @(
      [pscustomobject]@{ label = "ETF amount expansion"; pass = $Indicators.etfAmountRatio -ge 1.25 },
      [pscustomobject]@{ label = "Stock platform breakout"; pass = [bool]$Indicators.platformBreakout },
      [pscustomobject]@{ label = "OBV 60-day new high"; pass = [bool]$Indicators.obvNewHigh },
      [pscustomobject]@{ label = "MACD above zero"; pass = [bool]$Indicators.macdAboveZero }
    )
    New-Rule "avoidChase" "Avoid chasing" "ETF extension + extreme RSI + burst amount without follow-through" 18 $true @(
      [pscustomobject]@{ label = "ETF short-term extension"; pass = [bool]$Indicators.etfPremiumRisk },
      [pscustomobject]@{ label = "RSI extreme zone"; pass = $Indicators.rsi14 -ge 78 },
      [pscustomobject]@{ label = "Burst amount without follow-through"; pass = [bool]$Indicators.cannotContinueAfterBurst }
    )
    New-Rule "falseBreak" "False breakout guard" "ADX<20 + weak amount + weak index" 16 $true @(
      [pscustomobject]@{ label = "ADX below 20"; pass = $Indicators.adx14 -lt 20 },
      [pscustomobject]@{ label = "Weak amount"; pass = $Indicators.stockAmountRatio -lt 0.9 },
      [pscustomobject]@{ label = "Weak index"; pass = -not [bool]$Indicators.indexStrong }
    )
    New-Rule "takeProfit" "Trend take-profit" "Below MA20 with weaker ETF flow, or below MA60" 14 $true @(
      [pscustomobject]@{ label = "Below MA20 and ETF flow weak"; pass = (-not [bool]$Indicators.stockAboveMa20) -and [bool]$Indicators.etfFlowWeak },
      [pscustomobject]@{ label = "Below MA60"; pass = -not [bool]$Indicators.stockAboveMa60 }
    )
  )
}

function Get-Decision([double]$Score, $Rules) {
  $riskHits = @($Rules | Where-Object { $_.risk -and $_.hits -gt 0 }).Count
  if ($Score -ge 36 -and $riskHits -eq 0) {
    return [pscustomobject]@{ label = "Trend confirmed"; tone = "positive"; text = "Mid-trend and main-wave evidence are both strong." }
  }
  if ($Score -ge 18 -and $riskHits -le 1) {
    return [pscustomobject]@{ label = "Strong watch"; tone = "watch"; text = "Trend base is present; wait for further amount or flow confirmation." }
  }
  if ($riskHits -ge 2 -or $Score -lt 0) {
    return [pscustomobject]@{ label = "Caution"; tone = "danger"; text = "Chasing, false-breakout, or take-profit risks are active." }
  }
  [pscustomobject]@{ label = "Neutral"; tone = "neutral"; text = "Evidence is mixed; watch index, ETF flow, and stock price-volume alignment." }
}

function Invoke-Analyze([string]$Symbol, [string]$Etf, [string]$Index, [bool]$UseDemo) {
  $symbol = Normalize-Code $Symbol
  $requestedEtf = Normalize-OptionalCode $Etf
  $requestedIndex = Normalize-OptionalCode $Index
  $autoIndex = Get-AutoIndex $symbol
  $index = if ($requestedIndex) { $requestedIndex } else { $autoIndex.code }
  $warnings = New-Object System.Collections.Generic.List[string]
  $quotes = [ordered]@{}

  if ($UseDemo) {
    $warnings.Add("Demo data is enabled; remote market data was not requested.")
    $autoEtf = Resolve-AutoEtf $null $symbol
    if ($symbol -eq "600519") {
      $autoEtf = [pscustomobject]@{ code = "512690"; name = "Wine ETF"; confidence = "high"; reason = "Demo default for 600519."; matchedKeyword = "600519"; sourceText = $symbol }
    }
    $etf = if ($requestedEtf) { $requestedEtf } else { $autoEtf.code }
    $stockRows = $DemoStock
    $etfRows = $DemoEtf
    $indexRows = $DemoIndex
    $flows = New-DemoFlows $etfRows
    $quotes.stock = Get-QuoteFromSeries $symbol "Demo Stock" $stockRows
    $quotes.etf = Get-QuoteFromSeries $etf "Demo ETF" $etfRows
    $quotes.index = Get-QuoteFromSeries $index "Demo Index" $indexRows
  } else {
    try {
      $stockSecId = To-SecId $symbol "stock"
      $quotes.stock = Get-Quote $stockSecId $symbol
      $autoEtf = Resolve-AutoEtf $quotes.stock $symbol
      $etf = if ($requestedEtf) { $requestedEtf } else { $autoEtf.code }
      $etfSecId = To-SecId $etf "etf"
      $indexSecId = To-SecId $index "index"
      $stockRows = Get-Klines $stockSecId
      $etfRows = Get-Klines $etfSecId
      $indexRows = Get-Klines $indexSecId
      $quotes.etf = Get-Quote $etfSecId $etf
      $quotes.index = Get-Quote $indexSecId $index
    } catch {
      $warnings.Add("Remote market data unavailable; switched to demo data: $($_.Exception.Message)")
      $autoEtf = Resolve-AutoEtf $null $symbol
      $etf = if ($requestedEtf) { $requestedEtf } else { $autoEtf.code }
      $stockRows = $DemoStock
      $etfRows = $DemoEtf
      $indexRows = $DemoIndex
      $quotes.stock = Get-QuoteFromSeries $symbol "Demo Stock" $stockRows
      $quotes.etf = Get-QuoteFromSeries $etf "Demo ETF" $etfRows
      $quotes.index = Get-QuoteFromSeries $index "Demo Index" $indexRows
    }
    try {
      $flows = Get-FundFlow (To-SecId $etf "etf")
    } catch {
      $flows = Get-InferredFlow $etfRows
      $warnings.Add("ETF fund-flow API unavailable; using ETF price-volume proxy.")
    }
  }

  $indicators = Get-Indicators $stockRows $etfRows $indexRows $flows
  $rules = Get-Rules $indicators
  $score = [Math]::Round((Sum-Values (Get-Prop $rules "score")))

  [pscustomobject]@{
    ok = $true
    provider = if ($UseDemo) { "demo" } else { "eastmoney-public" }
    requestedAt = (Get-Date).ToUniversalTime().ToString("o")
    inputs = [pscustomobject]@{ symbol = $symbol; etf = $etf; index = $index }
    autoEtfCode = $etf
    autoEtfName = $autoEtf.name
    autoEtfConfidence = $autoEtf.confidence
    autoEtfReason = $autoEtf.reason
    autoEtfMatchedKeyword = $autoEtf.matchedKeyword
    autoEtfSourceText = $autoEtf.sourceText
    autoEtfVerified = [bool]$autoEtf.verified
    autoEtfHoldingRank = $autoEtf.holdingRank
    autoEtfHoldingWeight = $autoEtf.holdingWeight
    autoEtfReportDate = $autoEtf.reportDate
    autoEtfOverridden = [bool]$requestedEtf
    autoIndexCode = $index
    autoIndexName = $autoIndex.name
    autoIndexReason = $(if ($requestedIndex) { "Manual override" } else { $autoIndex.reason })
    autoIndexOverridden = [bool]$requestedIndex
    quotes = $quotes
    indicators = $indicators
    rules = $rules
    score = $score
    decision = Get-Decision $score $rules
    series = [pscustomobject]@{
      stock = Slice $stockRows -80 $stockRows.Count
      etf = Slice $etfRows -80 $etfRows.Count
      index = Slice $indexRows -80 $indexRows.Count
    }
    snapshots = [pscustomobject]@{
      stock = Get-Summary $stockRows
      etf = Get-Summary $etfRows
      index = Get-Summary $indexRows
    }
    warnings = $warnings.ToArray()
  }
}

function Get-Recommendations([int]$Limit = 5, [int]$Scan = 8, [bool]$UseDemo = $false) {
  $limitSafe = [Math]::Min([Math]::Max($Limit, 1), 10)
  $scanSafe = [Math]::Min([Math]::Max($Scan, $limitSafe), $RecommendUniverse.Count)
  $items = New-Object System.Collections.Generic.List[object]
  $errors = New-Object System.Collections.Generic.List[string]

  foreach ($candidate in (Slice $RecommendUniverse 0 $scanSafe)) {
    try {
      $analysis = Invoke-Analyze -Symbol $candidate.code -Etf "" -Index "" -UseDemo $UseDemo
      $riskHits = @($analysis.rules | Where-Object { $_.risk -and $_.hits -gt 0 }).Count
      $trendHits = @($analysis.rules | Where-Object { -not $_.risk -and $_.hits -gt 0 }).Count
      $items.Add([pscustomobject]@{
        symbol = $analysis.inputs.symbol
        name = $analysis.quotes.stock.name
        price = $analysis.quotes.stock.price
        pctChange = $analysis.quotes.stock.pctChange
        etf = $analysis.inputs.etf
        etfName = $analysis.autoEtfName
        etfVerified = $analysis.autoEtfVerified
        etfHoldingRank = $analysis.autoEtfHoldingRank
        etfHoldingWeight = $analysis.autoEtfHoldingWeight
        etfReportDate = $analysis.autoEtfReportDate
        index = $analysis.inputs.index
        score = $analysis.score
        decision = $analysis.decision
        riskHits = $riskHits
        trendHits = $trendHits
        rsi14 = $analysis.indicators.rsi14
        adx14 = $analysis.indicators.adx14
        stockMa60Rising = $analysis.indicators.stockMa60Rising
        stockAboveMa60 = $analysis.indicators.stockAboveMa60
        etfFlowStrong = $analysis.indicators.etfFlowStrong
        reason = Get-RecommendationReason $analysis $riskHits
      })
    } catch {
      $errors.Add("$($candidate.code): $($_.Exception.Message)")
    }
  }

  $ranked = @($items.ToArray() | Sort-Object `
    @{ Expression = { -[double]$_.score } }, `
    @{ Expression = { [int]$_.riskHits } }, `
    @{ Expression = { if ($_.etfVerified) { 0 } else { 1 } } }, `
    @{ Expression = { if ($null -ne $_.etfHoldingWeight) { -[double]$_.etfHoldingWeight } else { 0 } } } `
  )

  [pscustomobject]@{
    ok = $true
    provider = if ($UseDemo) { "demo" } else { "eastmoney-public" }
    requestedAt = (Get-Date).ToUniversalTime().ToString("o")
    scanned = $scanSafe
    limit = $limitSafe
    items = @(Slice $ranked 0 $limitSafe)
    warnings = $errors.ToArray()
  }
}

function Get-RecommendationReason($Analysis, [int]$RiskHits) {
  $parts = New-Object System.Collections.Generic.List[string]
  if ($Analysis.indicators.indexAboveMa60) { $parts.Add("Index above MA60") }
  if ($Analysis.indicators.stockMa60Rising) { $parts.Add("Stock MA60 rising") }
  if ($Analysis.indicators.stockAboveMa60) { $parts.Add("Stock above MA60") }
  if ($Analysis.indicators.etfFlowStrong) { $parts.Add("ETF flow positive") }
  if ($Analysis.indicators.macdAboveZero) { $parts.Add("MACD above zero") }
  if ($Analysis.autoEtfVerified) { $parts.Add("ETF holding verified") }
  if ($RiskHits -gt 0) { $parts.Add("Risk signals: $RiskHits") }
  return ($parts.ToArray() -join "; ")
}

$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $Port)
$listener.Start()
Write-Host "A-share trend judge running at http://localhost:$Port/"

try {
  while ($true) {
    $client = $listener.AcceptTcpClient()
    try {
      $stream = $client.GetStream()
      $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::ASCII, $false, 4096, $true)
      $requestLine = $reader.ReadLine()
      if ([string]::IsNullOrWhiteSpace($requestLine)) {
        $client.Close()
        continue
      }
      while ($true) {
        $line = $reader.ReadLine()
        if ([string]::IsNullOrEmpty($line)) { break }
      }

      $parts = $requestLine.Split(" ")
      $rawTarget = if ($parts.Count -gt 1) { $parts[1] } else { "/" }
      $pathAndQuery = $rawTarget.Split("?", 2)
      $absolutePath = $pathAndQuery[0]
      $query = if ($pathAndQuery.Count -gt 1) { Parse-Query $pathAndQuery[1] } else { @{} }

      try {
        if ($absolutePath -eq "/api/health") {
          Write-HttpJson $stream ([pscustomobject]@{ ok = $true; provider = "eastmoney-public"; time = (Get-Date).ToUniversalTime().ToString("o") })
          continue
        }

        if ($absolutePath -eq "/api/analyze") {
          $payload = Invoke-Analyze `
            -Symbol $(if ($query.ContainsKey("symbol")) { $query["symbol"] } else { "600519" }) `
            -Etf $(if ($query.ContainsKey("etf")) { $query["etf"] } else { "" }) `
            -Index $(if ($query.ContainsKey("index")) { $query["index"] } else { "" }) `
            -UseDemo $($query.ContainsKey("demo") -and $query["demo"] -eq "1")
          Write-HttpJson $stream $payload
          continue
        }

        if ($absolutePath -eq "/api/recommendations") {
          $limit = if ($query.ContainsKey("limit")) { [int]$query["limit"] } else { 5 }
          $scan = if ($query.ContainsKey("scan")) { [int]$query["scan"] } else { 8 }
          $payload = Get-Recommendations `
            -Limit $limit `
            -Scan $scan `
            -UseDemo $($query.ContainsKey("demo") -and $query["demo"] -eq "1")
          Write-HttpJson $stream $payload
          continue
        }

        $relative = [Uri]::UnescapeDataString($absolutePath.TrimStart("/"))
        if ([string]::IsNullOrWhiteSpace($relative)) { $relative = "index.html" }
        $target = [IO.Path]::GetFullPath((Join-Path $PublicDir $relative))
        $publicFull = [IO.Path]::GetFullPath($PublicDir)
        if (-not $target.StartsWith($publicFull, [StringComparison]::OrdinalIgnoreCase)) {
          Write-HttpText $stream "Forbidden" 403
          continue
        }
        if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
          Write-HttpText $stream "Not found" 404
          continue
        }
        Write-HttpResponse $stream ([IO.File]::ReadAllBytes($target)) 200 (Get-MimeType $target)
      } catch {
        Write-HttpJson $stream ([pscustomobject]@{
          ok = $false
          error = $_.Exception.Message
          hint = "Check that all codes are 6-digit A-share, ETF, or index codes, then retry."
        }) 500
      }
    } finally {
      $client.Close()
    }
  }
} finally {
  $listener.Stop()
}
