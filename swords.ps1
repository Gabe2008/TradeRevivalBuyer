# Sword skins only show up under their own tab in the catalog, so that tab gets its own check and its own list of what was already there.
$script:swKnown = @(); $script:swFront = @(); $script:swSold = @{}; $script:swTold = @{}; $script:swordAt = [datetime]::MinValue
# Opens the Sword Skins tab, looks for new ones, and buys them by the same rules as any drop. Afterwards the main loop goes back to All Items.
function Step-Swords($cfg) {
  $script:tab = 'Sword Skins'; $script:swordAt = Get-Date; $last = ''; $maybe = ''
  try { Open-Newest
    for ($look = 0; $look -lt 6; $look++) {
      if ($script:feedDrop -or !$script:online) { return }   # the News Feed just announced something: that goes first
      if ($look) { Pause-Ms 200 }
      $s = Get-State $true; if (!$s -or $s.cards.Count -lt 3 -or !$s.newestOn -or !(Test-AtTop $s)) { continue }
      # Still showing the normal list: the click on the tab was missed.
      if (@($s.cards | Where-Object { Test-In $_.name $script:known }).Count -ge 2) { $script:tabNow = ''; if ($look -lt 4) { Open-Newest }; continue }
      if (!$script:swKnown.Count) { $names = @($s.cards | ForEach-Object name); if (($names -join '|') -ne $last) { $last = $names -join '|'; continue }
        $script:swKnown = $names; $script:swFront = @($names | Select-Object -First 5); Say "Sword skins already here, so ignored: $($names -join ', ')"; return }
      $d = @(Find-Drops $s.cards $script:swKnown $script:swFront $script:handled)[0]
      # Everything listed after a known sword is older.
      $hit = $false; foreach ($c in $s.cards) { if (Test-In $c.name $script:handled) { continue }; if (Test-In $c.name $script:swKnown) { $hit = $true } elseif ($hit) { $script:swKnown += $c.name } }
      if (!$d) { $keep = $script:soldSince; $script:soldSince = $script:swSold
        try { foreach ($n in @(Get-OldSoldOut $s.cards $script:swKnown $script:handled (Get-Date))) { $script:swKnown = @($n) + $script:swKnown; $script:swFront = @($n) + $script:swFront } } finally { $script:swSold = $script:soldSince; $script:soldSince = $keep }
        return }
      $k = Get-Key $d.name; if ($maybe -ne $k) { $maybe = $k; continue }   # must be read the same way twice in a row
      Say "NEW SWORD SKIN: $($d.name), $(if ($d.price) { $d.price } else { 'unknown' }) credits, $($d.left) left" Green; [Console]::Beep(900, 200)
      $r = 'skipped'; $why = Get-DropSkip $d.price $s $cfg
      if ($d.odd) { Say "It has no stock count, so I'm leaving that one to you. Go look!" Magenta }
      elseif ($why) { Say "Skipped: $why" Yellow }
      elseif ($cfg.PracticeMode) { Say "PRACTICE: would have tried to buy $($d.name)." Cyan }
      else { $r = Buy-Drop $d ($script:swTold["no|$k"] -ge 1) }
      if ($r -in 'failed', 'nosale') { $script:swTold[$k]++; if ($r -eq 'nosale') { $script:swTold["no|$k"]++ } }
      if ($r -notin 'failed', 'nosale' -or $script:swTold[$k] -ge $(if ($r -eq 'failed') { 10 } else { 3 })) { $script:swKnown = @($d.name) + $script:swKnown; $script:handled = @($d.name) + $script:handled }
      $script:swordAt = [datetime]::MinValue; return }   # look again right away: another one may have dropped, or this one needs another try
  } finally { $script:tab = 'All Items' }
}
