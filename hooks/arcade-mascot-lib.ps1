# Shared rendering library for Arcade Neon Mascot (pure ASCII source for PS 5.1 safety)

function Escape-MascotXml {
  param([string]$Text)
  if ($null -eq $Text) { return '' }
  return [System.Security.SecurityElement]::Escape($Text)
}

function Wrap-MascotQuote {
  param(
    [string]$Text,
    [int]$MaxCols = 44,
    [int]$MaxLines = 3
  )
  if (-not $Text) { return @('') }
  $words = ($Text.Trim() -split '\s+')
  $lines = New-Object System.Collections.Generic.List[string]
  $current = ''

  foreach ($w in $words) {
    if ($current.Length -eq 0) {
      $current = $w
    } elseif (($current.Length + 1 + $w.Length) -le $MaxCols) {
      $current = "$current $w"
    } else {
      $lines.Add($current)
      $current = $w
    }
  }
  if ($current.Length -gt 0) {
    $lines.Add($current)
  }

  if ($lines.Count -gt $MaxLines) {
    # Merge overflow onto the last allowed line and trim gracefully if still too wide
    $keep = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt ($MaxLines - 1); $i++) {
      $keep.Add($lines[$i])
    }
    $rest = ($lines[($MaxLines - 1)..($lines.Count - 1)] -join ' ')
    if ($rest.Length -gt ($MaxCols + 4)) {
      $rest = $rest.Substring(0, ($MaxCols + 1)).TrimEnd() + '...'
    }
    $keep.Add($rest)
    return $keep.ToArray()
  }

  return $lines.ToArray()
}

function Read-MascotModeState {
  param([string]$ModePath)
  $defaultState = [pscustomobject]@{
    mode          = 'idle'
    aiBusy        = $false
    updatedAtTicks = [DateTime]::UtcNow.Ticks
    recentIndices = @()
  }
  if (-not (Test-Path -LiteralPath $ModePath)) {
    return $defaultState
  }
  try {
    $raw = [System.IO.File]::ReadAllText($ModePath, [System.Text.Encoding]::UTF8)
    if (-not $raw -or -not $raw.Trim()) { return $defaultState }
    $parsed = $raw | ConvertFrom-Json
    return [pscustomobject]@{
      mode          = if ($parsed.PSObject.Properties['mode']) { [string]$parsed.mode } else { 'idle' }
      aiBusy        = if ($parsed.PSObject.Properties['aiBusy']) { [bool]$parsed.aiBusy } else { $false }
      updatedAtTicks = if ($parsed.PSObject.Properties['updatedAtTicks']) { [int64]$parsed.updatedAtTicks } else { [DateTime]::UtcNow.Ticks }
      recentIndices = if ($parsed.PSObject.Properties['recentIndices'] -and ($null -ne $parsed.recentIndices)) { @($parsed.recentIndices | ForEach-Object { [int]$_ }) } else { @() }
    }
  } catch {
    return $defaultState
  }
}

function Select-MascotQuotes {
  param(
    [string]$QuotesPath,
    [int[]]$ExcludeIndices = @(),
    [int]$Count = 6
  )
  $emDash = [string][char]0x2014
  $bullet = [string][char]0x2022
  $fallback = @(
    [pscustomobject]@{
      index  = 0
      quote  = "Nao temos pouco tempo; desperdicamos muito."
      source = "Seneca $bullet Sobre a Brevidade da Vida"
    }
  )

  if (-not (Test-Path -LiteralPath $QuotesPath)) {
    return $fallback
  }
  try {
    $raw = [System.IO.File]::ReadAllText($QuotesPath, [System.Text.Encoding]::UTF8)
    # PS 5.1 emits a JSON array as ONE pipeline object: assign first, then enumerate
    $parsedQuotes = $raw | ConvertFrom-Json
    $all = @($parsedQuotes | ForEach-Object { $_ })
    if ($all.Count -eq 0) { return $fallback }

    $candidates = New-Object System.Collections.Generic.List[int]
    for ($i = 0; $i -lt $all.Count; $i++) {
      if ($ExcludeIndices -notcontains $i) {
        $candidates.Add($i)
      }
    }
    if ($candidates.Count -lt $Count) {
      $candidates.Clear()
      for ($i = 0; $i -lt $all.Count; $i++) { $candidates.Add($i) }
    }

    $rng = New-Object System.Random
    $picked = New-Object System.Collections.Generic.List[object]
    $take = [Math]::Min($Count, $candidates.Count)
    for ($k = 0; $k -lt $take; $k++) {
      $pos = $rng.Next(0, $candidates.Count)
      $idx = $candidates[$pos]
      $candidates.RemoveAt($pos)
      $item = $all[$idx]
      $picked.Add([pscustomobject]@{
        index  = $idx
        quote  = [string]$item.quote
        source = "$emDash " + [string]$item.source
      })
    }
    return $picked.ToArray()
  } catch {
    return $fallback
  }
}

function Build-ChatMascotSvg {
  param(
    [string]$Mode,
    [object[]]$Quotes
  )

  # Chat idle: no quotes (they cover the conversation); calm bot that starts a happy dance after 20s
  if ($Mode -eq 'idle') {
    return (Build-ChatIdleDanceSvg)
  }

  if ($Mode -eq 'thinking') {
    $accent      = '#FFD166'
    $bobSpeed    = '1.05s'
    $labelText   = 'pensando...'
    $badgeIcon   = '<g class="icon-pulse"><rect x="14" y="5" width="3" height="11" fill="#FFD166"/><rect x="10" y="9" width="11" height="3" fill="#FFD166"/><rect x="12" y="7" width="7" height="7" fill="#FF9F1C"/><rect x="14" y="9" width="3" height="3" fill="#FFFFFF"/></g>'
    $sparksLayer = '<rect x="18" y="38" width="4" height="4" fill="#FFD166" class="spark-a"/><rect x="96" y="42" width="4" height="4" fill="#FF6B9D" class="spark-b"/>'
    $eyesMarkup  = '<rect x="40" y="58" width="8" height="11" fill="#111322"/><rect x="68" y="58" width="8" height="11" fill="#111322"/><rect x="42" y="59" width="4" height="4" fill="#FFD166"/><rect x="70" y="59" width="4" height="4" fill="#FFD166"/>'
    $bubbleMarkup = @"
        <g class="thought-cloud">
          <rect x="2" y="0" width="112" height="21" rx="5" fill="#181B30" stroke="$accent" stroke-width="1.5"/>
          $badgeIcon
          <text x="66" y="14" text-anchor="middle" fill="$accent" font-family="Consolas, 'Courier New', monospace" font-size="10.5" font-weight="bold" text-rendering="geometricPrecision">$labelText</text>
          <rect x="49" y="24" width="5" height="4" rx="1" fill="#181B30" stroke="$accent" stroke-width="1"/>
          <rect x="54" y="30" width="3" height="3" fill="$accent"/>
        </g>
"@
    $extraCss = ''
  } elseif ($Mode -eq 'typing') {
    $accent      = '#00F5D4'
    $bobSpeed    = '1.75s'
    $labelText   = 'matutando...'
    $badgeIcon   = '<g class="icon-pulse"><rect x="12" y="5" width="7" height="7" fill="#00F5D4"/><rect x="14" y="7" width="3" height="3" fill="#FFFFFF"/><rect x="13" y="12" width="5" height="3" fill="#B298FF"/></g>'
    $sparksLayer = '<rect x="96" y="44" width="3" height="3" fill="#00F5D4" class="spark-a"/><rect x="20" y="42" width="3" height="3" fill="#B298FF" class="spark-b"/>'
    $eyesMarkup  = '<rect x="40" y="58" width="8" height="11" fill="#111322"/><rect x="68" y="58" width="8" height="11" fill="#111322"/><rect x="42" y="63" width="4" height="4" fill="#00F5D4"/><rect x="70" y="63" width="4" height="4" fill="#00F5D4"/>'
    $bubbleMarkup = @"
        <g class="thought-cloud">
          <rect x="2" y="0" width="112" height="21" rx="5" fill="#181B30" stroke="$accent" stroke-width="1.5"/>
          $badgeIcon
          <text x="66" y="14" text-anchor="middle" fill="$accent" font-family="Consolas, 'Courier New', monospace" font-size="10.5" font-weight="bold" text-rendering="geometricPrecision">$labelText</text>
          <rect x="49" y="24" width="5" height="4" rx="1" fill="#181B30" stroke="$accent" stroke-width="1"/>
          <rect x="54" y="30" width="3" height="3" fill="$accent"/>
        </g>
"@
    $extraCss = ''
  } else {
    # Idle philosophical contemplation mode
    $accent      = '#B298FF'
    $bobSpeed    = '2.8s'
    $sparksLayer = '<rect x="96" y="44" width="3" height="3" fill="#00F5D4" class="spark-a"/><rect x="19" y="40" width="3" height="3" fill="#B298FF" class="spark-b"/>'
    $eyesMarkup  = '<rect x="40" y="58" width="8" height="11" fill="#111322"/><rect x="68" y="58" width="8" height="11" fill="#111322"/><rect x="41" y="59" width="4" height="4" fill="#B298FF"/><rect x="69" y="59" width="4" height="4" fill="#B298FF"/>'

    $slideCount = [Math]::Max(1, $Quotes.Count)
    $secPerSlide = 12
    $totalSec = $slideCount * $secPerSlide
    $slotPct = [Math]::Round((100.0 / $slideCount), 2)
    $fadeInPct = [Math]::Round([Math]::Min(2.2, ($slotPct * 0.14)), 2)
    $fadeOutStartPct = [Math]::Round(($slotPct - $fadeInPct), 2)

    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $sTotal = $totalSec.ToString($inv)
    $sIn    = $fadeInPct.ToString($inv)
    $sHold  = $fadeOutStartPct.ToString($inv)
    $sEnd   = $slotPct.ToString($inv)

    $delayRules = New-Object System.Text.StringBuilder
    $slidesSb   = New-Object System.Text.StringBuilder
    $lQuote  = [string][char]0x201C
    $rQuote  = [string][char]0x201D

    for ($i = 0; $i -lt $slideCount; $i++) {
      $delaySec = ($i * $secPerSlide).ToString($inv)
      [void]$delayRules.AppendLine("    .quote-slide-$i { animation-delay: ${delaySec}s; }")

      $qObj = $Quotes[$i]
      $qText = $lQuote + $qObj.quote + $rQuote
      $wrapped = @(Wrap-MascotQuote -Text $qText -MaxCols 45 -MaxLines 3)

      if ($wrapped.Count -eq 1) {
        $yCoords = @(-21)
        $srcY = 5
      } elseif ($wrapped.Count -eq 2) {
        $yCoords = @(-28, -14)
        $srcY = 7
      } else {
        $yCoords = @(-35, -22, -9)
        $srcY = 10
      }

      [void]$slidesSb.AppendLine("          <g class=`"quote-slide quote-slide-$i`" text-rendering=`"geometricPrecision`" shape-rendering=`"geometricPrecision`">")
      for ($ln = 0; $ln -lt $wrapped.Count; $ln++) {
        $escLine = Escape-MascotXml $wrapped[$ln]
        $yy = $yCoords[$ln]
        [void]$slidesSb.AppendLine("            <text x=`"-192`" y=`"$yy`" fill=`"#EEF1FF`" font-family=`"Consolas, 'Courier New', monospace`" font-size=`"9.8`">$escLine</text>")
      }
      $rawSrc = [string]$qObj.source
      if ($rawSrc.Length -gt 58) {
        $rawSrc = $rawSrc.Substring(0, 55) + '...'
      }
      $escSrc = Escape-MascotXml $rawSrc
      [void]$slidesSb.AppendLine("            <text x=`"104`" y=`"$srcY`" text-anchor=`"end`" fill=`"#00F5D4`" font-family=`"Consolas, 'Courier New', monospace`" font-size=`"8.8`" font-weight=`"bold`">$escSrc</text>")
      [void]$slidesSb.AppendLine("          </g>")
    }

    if ($slideCount -gt 1) {
      $extraCss = @"
    @keyframes quoteCycle {
      0% { opacity: 0; transform: translateY(2px); }
      ${sIn}% { opacity: 1; transform: translateY(0px); }
      ${sHold}% { opacity: 1; transform: translateY(0px); }
      ${sEnd}%, 100% { opacity: 0; transform: translateY(-2px); }
    }
    .quote-slide { opacity: 0; animation: quoteCycle ${sTotal}s ease-in-out infinite; }
$($delayRules.ToString().TrimEnd())
"@
    } else {
      $extraCss = "    .quote-slide { opacity: 1; }"
    }

    $bubbleMarkup = @"
        <g class="thought-cloud">
          <rect x="-226" y="-52" width="340" height="73" rx="6" fill="#16192E" stroke="$accent" stroke-width="1.5"/>
          <rect x="-220" y="-50" width="328" height="1" fill="#00F5D4" opacity="0.32"/>
          <!-- Open Book Pixel Icon -->
          <g>
            <rect x="-216" y="-38" width="17" height="11" fill="#4E31CC"/>
            <rect x="-215" y="-39" width="7" height="10" fill="#EEF1FF"/>
            <rect x="-207" y="-39" width="7" height="10" fill="#D8DEFF"/>
            <rect x="-208" y="-38" width="1" height="10" fill="#6D4AFF"/>
            <rect x="-209" y="-44" width="3" height="3" fill="#00F5D4" class="icon-pulse"/>
          </g>
$($slidesSb.ToString().TrimEnd())
          <rect x="49" y="24" width="5" height="4" rx="1" fill="#16192E" stroke="$accent" stroke-width="1"/>
          <rect x="54" y="30" width="3" height="3" fill="$accent"/>
        </g>
"@
  }

  return @"
<svg xmlns="http://www.w3.org/2000/svg" width="100%" height="100%">
  <style>
    @keyframes botBob {
      0%, 100% { transform: translateY(0px); }
      50% { transform: translateY(-4px); }
    }
    @keyframes eyeBlink {
      0%, 91%, 100% { transform: scaleY(1); }
      95% { transform: scaleY(0.14); }
    }
    @keyframes thoughtFloat {
      0%, 100% { transform: translateY(0px); }
      50% { transform: translateY(-2.5px); }
    }
    @keyframes iconPulse {
      0%, 100% { opacity: 1; }
      50% { opacity: 0.45; }
    }
    @keyframes sparkRise {
      0%, 100% { opacity: 0.25; transform: translateY(0px); }
      50% { opacity: 1; transform: translateY(-4px); }
    }
    .bot-group { animation: botBob $bobSpeed ease-in-out infinite; }
    .bot-eyes { transform-origin: 58px 63px; animation: eyeBlink 3.9s infinite; }
    .thought-cloud { animation: thoughtFloat 2.1s ease-in-out infinite; }
    .icon-pulse { animation: iconPulse 1.3s ease-in-out infinite; }
    .spark-a { animation: sparkRise 1.7s ease-in-out infinite; }
    .spark-b { animation: sparkRise 1.4s ease-in-out infinite 0.4s; }
$extraCss
    @media (prefers-reduced-motion: reduce) {
      .bot-group, .bot-eyes, .thought-cloud, .icon-pulse, .spark-a, .spark-b { animation: none; }
      .quote-slide { animation: none !important; opacity: 0 !important; }
      .quote-slide-0 { opacity: 1 !important; }
    }
  </style>

  <svg x="100%" y="100%" overflow="visible">
    <!-- Calibrated 18px inside right boundary and feet 3px above the -96px composer top border: zero clipping! -->
    <g transform="translate(-132, -196)" shape-rendering="crispEdges">
      <g class="bot-group">
$bubbleMarkup

        $sparksLayer

        <!-- Antenna -->
        <rect x="53" y="35" width="10" height="6" fill="$accent" class="icon-pulse"/>
        <rect x="56" y="41" width="4" height="6" fill="#B298FF"/>

        <!-- Robot Blocky Body -->
        <rect x="38" y="47" width="40" height="5" fill="#8B6EFF"/>
        <rect x="30" y="52" width="56" height="29" fill="#6D4AFF"/>
        <rect x="38" y="81" width="40" height="5" fill="#4E31CC"/>

        <!-- Arms -->
        <rect x="22" y="60" width="8" height="12" fill="#4E31CC"/>
        <rect x="86" y="56" width="8" height="12" fill="$accent"/>

        <!-- Eyes -->
        <g class="bot-eyes">$eyesMarkup</g>

        <!-- Cheeks -->
        <rect x="34" y="71" width="6" height="3" fill="#FF6B9D"/>
        <rect x="76" y="71" width="6" height="3" fill="#FF6B9D"/>

        <!-- 4 Pixel Legs (bottom at y=97 => global -99px, cleanly perched on top of composer!) -->
        <rect x="38" y="86" width="6" height="11" fill="#4E31CC"/>
        <rect x="48" y="86" width="6" height="11" fill="#371F9E"/>
        <rect x="62" y="86" width="6" height="11" fill="#371F9E"/>
        <rect x="72" y="86" width="6" height="11" fill="#4E31CC"/>
      </g>
    </g>
  </svg>
</svg>
"@
}

function Build-ChatIdleDanceSvg {
  # Static SVG: CSS delays do the timing. 0-20s calm (no bubble); after 20s happy ^^ face, hip-sway dance, music notes.
  return @'
<svg xmlns="http://www.w3.org/2000/svg" width="100%" height="100%">
  <style>
    @keyframes botBob {
      0%, 100% { transform: translateY(0px); }
      50% { transform: translateY(-3px); }
    }
    @keyframes eyeBlink {
      0%, 91%, 100% { transform: scaleY(1); }
      95% { transform: scaleY(0.14); }
    }
    @keyframes iconPulse {
      0%, 100% { opacity: 1; }
      50% { opacity: 0.45; }
    }
    @keyframes showLater { to { opacity: 1; } }
    @keyframes hideLater { to { opacity: 0; } }
    @keyframes hipSway {
      0%, 100% { transform: rotate(0deg) translateX(0px); }
      25% { transform: rotate(-10deg) translateX(-3px); }
      50% { transform: rotate(0deg) translateX(0px) translateY(-2px); }
      75% { transform: rotate(10deg) translateX(3px); }
    }
    @keyframes stepL {
      0%, 50%, 100% { transform: translateY(0px); }
      25% { transform: translateY(-3px); }
    }
    @keyframes stepR {
      0%, 50%, 100% { transform: translateY(0px); }
      75% { transform: translateY(-3px); }
    }
    @keyframes armUpL {
      0%, 50%, 100% { transform: translateY(0px); }
      25% { transform: translateY(-7px); }
    }
    @keyframes armUpR {
      0%, 50%, 100% { transform: translateY(0px); }
      75% { transform: translateY(-7px); }
    }
    @keyframes discoFill {
      0%, 100% { fill: #00F5D4; }
      33% { fill: #FF6B9D; }
      66% { fill: #FFD166; }
    }
    @keyframes noteRise {
      0% { opacity: 0; transform: translateY(6px); }
      20% { opacity: 1; }
      100% { opacity: 0; transform: translateY(-16px); }
    }
    .bot-group { animation: botBob 2.8s ease-in-out infinite; }
    .bot-eyes { transform-origin: 58px 63px; animation: eyeBlink 3.9s infinite; }
    .calm { animation: hideLater 0.35s ease-out 20s forwards; }
    .happy { opacity: 0; animation: showLater 0.35s ease-out 20s forwards; }
    .dancer { transform-origin: 58px 86px; animation: hipSway 0.8s ease-in-out 20s infinite; }
    .leg-l { animation: stepL 0.8s ease-in-out 20s infinite; }
    .leg-r { animation: stepR 0.8s ease-in-out 20s infinite; }
    .arm-l { animation: armUpL 0.8s ease-in-out 20s infinite; }
    .arm-r { animation: armUpR 0.8s ease-in-out 20s infinite; }
    .disco { animation: iconPulse 1.6s ease-in-out infinite, discoFill 1.2s steps(1, end) 20s infinite; }
    .note-a { opacity: 0; animation: noteRise 1.8s ease-out 20s infinite; }
    .note-b { opacity: 0; animation: noteRise 1.8s ease-out 20.9s infinite; }
    @media (prefers-reduced-motion: reduce) {
      .bot-group, .bot-eyes, .dancer, .leg-l, .leg-r, .arm-l, .arm-r, .disco, .note-a, .note-b { animation: none; }
    }
  </style>

  <svg x="100%" y="100%" overflow="visible">
    <g transform="translate(-132, -196)" shape-rendering="crispEdges">
      <g class="bot-group">
        <!-- Music notes (only after 20s) -->
        <g class="happy">
          <g class="note-a">
            <rect x="15" y="18" width="2" height="9" fill="#00F5D4"/>
            <rect x="11" y="25" width="5" height="4" fill="#00F5D4"/>
            <rect x="17" y="18" width="4" height="2" fill="#00F5D4"/>
          </g>
          <g class="note-b">
            <rect x="100" y="12" width="2" height="9" fill="#FF6B9D"/>
            <rect x="96" y="19" width="5" height="4" fill="#FF6B9D"/>
            <rect x="108" y="12" width="2" height="9" fill="#FF6B9D"/>
            <rect x="104" y="19" width="5" height="4" fill="#FF6B9D"/>
            <rect x="100" y="12" width="10" height="2" fill="#FF6B9D"/>
          </g>
        </g>

        <!-- Legs (drawn first so the swaying body overlaps them) -->
        <g class="leg-l">
          <rect x="38" y="86" width="6" height="11" fill="#4E31CC"/>
          <rect x="48" y="86" width="6" height="11" fill="#371F9E"/>
        </g>
        <g class="leg-r">
          <rect x="62" y="86" width="6" height="11" fill="#371F9E"/>
          <rect x="72" y="86" width="6" height="11" fill="#4E31CC"/>
        </g>

        <g class="dancer">
          <!-- Antenna -->
          <rect x="53" y="35" width="10" height="6" fill="#B298FF" class="disco"/>
          <rect x="56" y="41" width="4" height="6" fill="#B298FF"/>

          <!-- Body -->
          <rect x="38" y="47" width="40" height="5" fill="#8B6EFF"/>
          <rect x="30" y="52" width="56" height="29" fill="#6D4AFF"/>
          <rect x="38" y="81" width="40" height="5" fill="#4E31CC"/>

          <!-- Arms -->
          <rect class="arm-l" x="22" y="60" width="8" height="12" fill="#4E31CC"/>
          <rect class="arm-r disco" x="86" y="58" width="8" height="12" fill="#B298FF"/>

          <!-- Calm face (first 20s) -->
          <g class="calm">
            <g class="bot-eyes">
              <rect x="40" y="58" width="8" height="11" fill="#111322"/>
              <rect x="68" y="58" width="8" height="11" fill="#111322"/>
              <rect x="41" y="59" width="4" height="4" fill="#B298FF"/>
              <rect x="69" y="59" width="4" height="4" fill="#B298FF"/>
            </g>
          </g>

          <!-- Happy face: ^ ^ eyes + open smile -->
          <g class="happy">
            <rect x="39" y="63" width="3" height="3" fill="#111322"/>
            <rect x="42" y="60" width="4" height="3" fill="#111322"/>
            <rect x="46" y="63" width="3" height="3" fill="#111322"/>
            <rect x="67" y="63" width="3" height="3" fill="#111322"/>
            <rect x="70" y="60" width="4" height="3" fill="#111322"/>
            <rect x="74" y="63" width="3" height="3" fill="#111322"/>
            <rect x="50" y="70" width="16" height="3" fill="#111322"/>
            <rect x="52" y="73" width="12" height="3" fill="#111322"/>
            <rect x="55" y="74" width="6" height="2" fill="#FF6B9D"/>
          </g>

          <!-- Cheeks -->
          <rect x="33" y="70" width="6" height="3" fill="#FF6B9D"/>
          <rect x="77" y="70" width="6" height="3" fill="#FF6B9D"/>
        </g>
      </g>
    </g>
  </svg>
</svg>
'@
}

function Build-HomeMascotSvg {
  param(
    [string]$Mode,
    [object[]]$Quotes
  )

  if ($Mode -eq 'typing' -or $Mode -eq 'thinking') {
    $accent = if ($Mode -eq 'thinking') { '#FFD166' } else { '#00F5D4' }
    $label  = if ($Mode -eq 'thinking') { 'pensando...' } else { 'matutando...' }
    $extraHomeCss = ''
    $botOffset = 'translate(0, 0)'
    $bubbleMarkup = @"
    <rect x="536" y="68" width="128" height="24" rx="5" fill="#181B30" stroke="$accent" stroke-width="1.5"/>
    <rect x="546" y="74" width="8" height="8" fill="$accent" class="ant-glow"/>
    <rect x="548" y="76" width="4" height="4" fill="#FFFFFF"/>
    <rect x="547" y="82" width="6" height="3" fill="#B298FF"/>
    <text x="608" y="84" text-anchor="middle" fill="$accent" font-family="Consolas, 'Courier New', monospace" font-size="11.5" font-weight="bold" text-rendering="geometricPrecision">$label</text>
    <rect x="590" y="95" width="6" height="5" fill="#181B30" stroke="$accent" stroke-width="1"/>
    <rect x="596" y="102" width="4" height="4" fill="$accent"/>
"@
  } else {
    $accent = '#B298FF'
    $botOffset = 'translate(0, 44)'
    $slideCount = [Math]::Max(1, $Quotes.Count)
    $secPerSlide = 12
    $totalSec = $slideCount * $secPerSlide
    $slotPct = [Math]::Round((100.0 / $slideCount), 2)
    $fadeInPct = [Math]::Round([Math]::Min(2.2, ($slotPct * 0.14)), 2)
    $fadeOutStartPct = [Math]::Round(($slotPct - $fadeInPct), 2)

    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $sTotal = $totalSec.ToString($inv)
    $sIn    = $fadeInPct.ToString($inv)
    $sHold  = $fadeOutStartPct.ToString($inv)
    $sEnd   = $slotPct.ToString($inv)

    $delayRules = New-Object System.Text.StringBuilder
    $slidesSb   = New-Object System.Text.StringBuilder
    $lQuote  = [string][char]0x201C
    $rQuote  = [string][char]0x201D

    for ($i = 0; $i -lt $slideCount; $i++) {
      $delaySec = ($i * $secPerSlide).ToString($inv)
      [void]$delayRules.AppendLine("      .quote-slide-$i { animation-delay: ${delaySec}s; }")

      $qObj = $Quotes[$i]
      $qText = $lQuote + $qObj.quote + $rQuote
      $wrapped = @(Wrap-MascotQuote -Text $qText -MaxCols 46 -MaxLines 3)

      if ($wrapped.Count -eq 1) {
        $yCoords = @(98)
        $srcY = 124
      } elseif ($wrapped.Count -eq 2) {
        $yCoords = @(90, 105)
        $srcY = 126
      } else {
        $yCoords = @(83, 97, 111)
        $srcY = 129
      }

      [void]$slidesSb.AppendLine("    <g class=`"quote-slide quote-slide-$i`" text-rendering=`"geometricPrecision`" shape-rendering=`"geometricPrecision`">")
      for ($ln = 0; $ln -lt $wrapped.Count; $ln++) {
        $escLine = Escape-MascotXml $wrapped[$ln]
        $yy = $yCoords[$ln]
        [void]$slidesSb.AppendLine("      <text x=`"458`" y=`"$yy`" fill=`"#EEF1FF`" font-family=`"Consolas, 'Courier New', monospace`" font-size=`"10.2`">$escLine</text>")
      }
      $rawSrc = [string]$qObj.source
      if ($rawSrc.Length -gt 60) {
        $rawSrc = $rawSrc.Substring(0, 57) + '...'
      }
      $escSrc = Escape-MascotXml $rawSrc
      [void]$slidesSb.AppendLine("      <text x=`"768`" y=`"$srcY`" text-anchor=`"end`" fill=`"#00F5D4`" font-family=`"Consolas, 'Courier New', monospace`" font-size=`"9.2`" font-weight=`"bold`">$escSrc</text>")
      [void]$slidesSb.AppendLine("    </g>")
    }

    if ($slideCount -gt 1) {
      $extraHomeCss = @"
      @keyframes quoteCycle {
        0% { opacity: 0; transform: translateY(2px); }
        ${sIn}% { opacity: 1; transform: translateY(0px); }
        ${sHold}% { opacity: 1; transform: translateY(0px); }
        ${sEnd}%, 100% { opacity: 0; transform: translateY(-2px); }
      }
      .quote-slide { opacity: 0; animation: quoteCycle ${sTotal}s ease-in-out infinite; }
$($delayRules.ToString().TrimEnd())
"@
    } else {
      $extraHomeCss = "      .quote-slide { opacity: 1; }"
    }

    $bubbleMarkup = @"
    <rect x="420" y="64" width="360" height="74" rx="6" fill="#16192E" stroke="$accent" stroke-width="1.5"/>
    <rect x="426" y="66" width="348" height="1" fill="#00F5D4" opacity="0.32"/>
    <rect x="432" y="79" width="17" height="11" fill="#4E31CC"/>
    <rect x="433" y="78" width="7" height="10" fill="#EEF1FF"/>
    <rect x="441" y="78" width="7" height="10" fill="#D8DEFF"/>
    <rect x="440" y="79" width="1" height="10" fill="#6D4AFF"/>
    <rect x="439" y="73" width="3" height="3" fill="#00F5D4" class="ant-glow"/>
$($slidesSb.ToString().TrimEnd())
    <rect x="590" y="141" width="6" height="5" fill="#16192E" stroke="$accent" stroke-width="1"/>
    <rect x="596" y="148" width="4" height="4" fill="$accent"/>
"@
  }

  return @"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 800" preserveAspectRatio="xMidYMid slice">
  <defs>
    <radialGradient id="nebulaViolet" cx="50%" cy="24%" r="42%">
      <stop offset="0%" stop-color="#6D4AFF" stop-opacity="0.34"/>
      <stop offset="55%" stop-color="#00F5D4" stop-opacity="0.10"/>
      <stop offset="100%" stop-color="#111322" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="gridLine" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#7C5CFF" stop-opacity="0.0"/>
      <stop offset="40%" stop-color="#7C5CFF" stop-opacity="0.22"/>
      <stop offset="100%" stop-color="#00F5D4" stop-opacity="0.08"/>
    </linearGradient>
    <style>
      @keyframes floatBot {
        0%, 100% { transform: translateY(0px); }
        50% { transform: translateY(-8px); }
      }
      @keyframes blinkEyes {
        0%, 92%, 100% { transform: scaleY(1); }
        95% { transform: scaleY(0.12); }
      }
      @keyframes waveArm {
        0%, 100% { transform: translateY(0px); }
        50% { transform: translateY(-5px); }
      }
      @keyframes pulseAntenna {
        0%, 100% { opacity: 1; }
        50% { opacity: 0.45; }
      }
      @keyframes twinkle {
        0%, 100% { opacity: 0.25; transform: scale(1); }
        50% { opacity: 0.95; transform: scale(1.25); }
      }
      .bot-hover { animation: floatBot 2.6s ease-in-out infinite; }
      .bot-eyes { transform-origin: 600px 163px; animation: blinkEyes 4.2s infinite; }
      .bot-arm-r { animation: waveArm 1.4s ease-in-out infinite; }
      .ant-glow { animation: pulseAntenna 1.6s ease-in-out infinite; }
      .star-a { transform-box: fill-box; transform-origin: center; animation: twinkle 3.1s ease-in-out infinite; }
      .star-b { transform-box: fill-box; transform-origin: center; animation: twinkle 2.4s ease-in-out infinite 0.9s; }
      .star-c { transform-box: fill-box; transform-origin: center; animation: twinkle 3.8s ease-in-out infinite 1.5s; }
$extraHomeCss
      @media (prefers-reduced-motion: reduce) {
        .bot-hover, .bot-eyes, .bot-arm-r, .ant-glow, .star-a, .star-b, .star-c { animation: none; }
        .quote-slide { animation: none !important; opacity: 0 !important; }
        .quote-slide-0 { opacity: 1 !important; }
      }
    </style>
  </defs>

  <rect width="1200" height="800" fill="#111322"/>
  <rect width="1200" height="800" fill="url(#nebulaViolet)"/>

  <g stroke="url(#gridLine)" stroke-width="1" opacity="0.65">
    <line x1="600" y1="220" x2="80" y2="800"/>
    <line x1="600" y1="220" x2="260" y2="800"/>
    <line x1="600" y1="220" x2="430" y2="800"/>
    <line x1="600" y1="220" x2="600" y2="800"/>
    <line x1="600" y1="220" x2="770" y2="800"/>
    <line x1="600" y1="220" x2="940" y2="800"/>
    <line x1="600" y1="220" x2="1120" y2="800"/>
    <line x1="120" y1="300" x2="1080" y2="300" stroke="#7C5CFF" stroke-opacity="0.14"/>
    <line x1="80" y1="380" x2="1120" y2="380" stroke="#7C5CFF" stroke-opacity="0.16"/>
    <line x1="40" y1="480" x2="1160" y2="480" stroke="#00F5D4" stroke-opacity="0.12"/>
  </g>

  <g shape-rendering="crispEdges">
    <rect x="210" y="96" width="6" height="6" fill="#00F5D4" class="star-a"/>
    <rect x="330" y="150" width="4" height="4" fill="#FF6B9D" class="star-b"/>
    <rect x="465" y="88" width="5" height="5" fill="#FFE66D" class="star-c"/>
    <rect x="735" y="92" width="5" height="5" fill="#00F5D4" class="star-b"/>
    <rect x="860" y="146" width="6" height="6" fill="#FF6B9D" class="star-a"/>
    <rect x="980" y="102" width="4" height="4" fill="#7C5CFF" class="star-c"/>
    <rect x="275" y="238" width="4" height="4" fill="#00F5D4" class="star-c"/>
    <rect x="915" y="232" width="5" height="5" fill="#FFE66D" class="star-b"/>
  </g>

  <g class="bot-hover" shape-rendering="crispEdges">
$bubbleMarkup
    <g transform="$botOffset">
      <rect x="556" y="226" width="88" height="6" fill="$accent" opacity="0.35"/>
      <rect x="568" y="232" width="64" height="4" fill="#6D4AFF" opacity="0.45"/>

      <rect x="592" y="110" width="16" height="10" fill="$accent" class="ant-glow"/>
      <rect x="597" y="120" width="6" height="10" fill="#B298FF"/>

      <rect x="560" y="130" width="80" height="10" fill="#8B6EFF"/>
      <rect x="548" y="140" width="104" height="48" fill="#6D4AFF"/>
      <rect x="560" y="188" width="80" height="10" fill="#4E31CC"/>

      <rect x="534" y="156" width="14" height="20" fill="#4E31CC"/>
      <rect x="652" y="148" width="14" height="20" fill="$accent" class="bot-arm-r"/>

      <g class="bot-eyes">
        <rect x="570" y="154" width="12" height="18" fill="#111322"/>
        <rect x="618" y="154" width="12" height="18" fill="#111322"/>
        <rect x="570" y="158" width="6" height="6" fill="$accent"/>
        <rect x="618" y="158" width="6" height="6" fill="$accent"/>
      </g>

      <rect x="558" y="174" width="10" height="5" fill="#FF6B9D" opacity="0.9"/>
      <rect x="632" y="174" width="10" height="5" fill="#FF6B9D" opacity="0.9"/>

      <rect x="562" y="198" width="10" height="18" fill="#4E31CC"/>
      <rect x="582" y="198" width="10" height="18" fill="#371F9E"/>
      <rect x="608" y="198" width="10" height="18" fill="#371F9E"/>
      <rect x="628" y="198" width="10" height="18" fill="#4E31CC"/>
    </g>
  </g>
</svg>
"@
}

function Write-MascotAtomicFile {
  param(
    [string]$TargetPath,
    [string]$Content
  )
  $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
  $dir = Split-Path -Parent $TargetPath
  if (-not (Test-Path -LiteralPath $dir)) {
    [void](New-Item -ItemType Directory -Path $dir -Force)
  }
  $tmp = "$TargetPath." + [Guid]::NewGuid().ToString('N').Substring(0, 8) + ".tmp"
  [System.IO.File]::WriteAllText($tmp, $Content, $utf8NoBom)
  Move-Item -LiteralPath $tmp -Destination $TargetPath -Force
}

function Set-MascotStateAndRender {
  param(
    [string]$PluginDir,
    [ValidateSet('idle', 'typing', 'thinking')]
    [string]$Mode,
    [bool]$AiBusy
  )

  $dataDir       = Join-Path $PluginDir 'data'
  $modePath      = Join-Path $dataDir 'mascot-mode.json'
  $quotesPath    = Join-Path $dataDir 'quotes.json'
  $chatSvgPath   = Join-Path $PluginDir 'assets\chat-arcade.svg'
  $homeSvgPath   = Join-Path $PluginDir 'assets\home-arcade.svg'
  $themeJsonPath = Join-Path $PluginDir 'themes\arcade-neon.json'

  $prevState = Read-MascotModeState -ModePath $modePath
  $recent = @($prevState.recentIndices)
  $selectedQuotes = @()

  if ($Mode -eq 'idle') {
    $selectedQuotes = @(Select-MascotQuotes -QuotesPath $quotesPath -ExcludeIndices $recent -Count 10)
    $newIds = @($selectedQuotes | ForEach-Object { [int]$_.index })
    $combined = @($newIds + $recent)
    if ($combined.Count -gt 30) {
      $recent = @($combined[0..29])
    } else {
      $recent = $combined
    }
  }

  $newStateObj = [ordered]@{
    mode           = $Mode
    aiBusy         = $AiBusy
    updatedAtTicks = [DateTime]::UtcNow.Ticks
    recentIndices  = $recent
  }
  $stateJson = $newStateObj | ConvertTo-Json -Compress
  Write-MascotAtomicFile -TargetPath $modePath -Content $stateJson

  if (Test-Path -LiteralPath (Split-Path -Parent $chatSvgPath)) {
    $chatSvg = Build-ChatMascotSvg -Mode $Mode -Quotes $selectedQuotes
    Write-MascotAtomicFile -TargetPath $chatSvgPath -Content $chatSvg

    $homeSvg = Build-HomeMascotSvg -Mode $Mode -Quotes $selectedQuotes
    Write-MascotAtomicFile -TargetPath $homeSvgPath -Content $homeSvg

    if (Test-Path -LiteralPath $themeJsonPath) {
      (Get-Item -LiteralPath $themeJsonPath).LastWriteTime = Get-Date
    }
  }
}
