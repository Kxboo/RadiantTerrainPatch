# RadiantTerrainPatch - lets the Black Ops 3 Mod Tools' Radiant load pictures up to 8192 x 8192 (stock stops at 4096).
# It edits YOUR OWN Radiant_modtools.exe, byte by byte, and keeps the stock file beside it. No Treyarch file is in this download.
#
#   Double-click RadiantPatch.bat                         a small menu
#   RadiantPatch.ps1 -Action status                       says what your Radiant is
#   RadiantPatch.ps1 -Action on                           8K pictures
#   RadiantPatch.ps1 -Action on -Probes                   8K pictures + 284 light probes in one sun volume (stock: 250)
#   RadiantPatch.ps1 -Action off                          stock Radiant again
#   -Bo3 "<Black Ops 3 folder>"                           only needed when it is not found by itself
param([ValidateSet('menu','status','on','off')][string]$Action = 'menu', [switch]$Probes, [string]$Bo3 = '', [string]$Steam = '')
$ErrorActionPreference = 'Stop'

# The four Radiants this tool knows, by SHA-256. Any other file is left alone.
$KNOWN = @{
    'b44c6d21426b9e33b4463345020671613efdc7678bd39e3b36d54634eb851091' = @{ big = $false; probes = $false; name = 'stock' }
    '1b4e38b7bcbc35c03bf024e5ee26eb7bff30a300f4c3559eaa67c852b89c9e26' = @{ big = $true;  probes = $false; name = '8K pictures' }
    '9ae83b19079d193595361fd6b686d11908bf96162ef19fafffa7e4ee273b5110' = @{ big = $false; probes = $true;  name = '284 light probes' }
    'dba9451719f9d446195788f452cf3f27c3350024f69b1f57f022a277ad6ff6d5' = @{ big = $true;  probes = $true;  name = '8K pictures + 284 light probes' }
}
# file offset, stock bytes, new bytes
$EDITS_8K = @(
    @(17235962, '4181f800100000', '4181f800200000'),                                                  # width limit  4096 -> 8192
    @(17235975, '4181f900100000', '4181f900200000'),                                                  # height limit 4096 -> 8192
    @(17233447, '0faf4f040faf0fc1e903', 'e9710000009090909090'),                                      # memory size: go to the 64-bit sum below
    @(17233565, 'cccccccccccccccccccccccccccccccccccccc', '0faf4f048b07480fafc848c1e903e981ffffff'),  # the 64-bit sum (32 bits overflow at 8K)
    @(70259468, '9d020701', 'b0020701')                                                               # unwind table covers the added code
)
$EDITS_PROBES = @(
    @(5360325,  '813c03fa000000', '813c031c010000'),   # probes allowed in a sun volume 250 -> 284
    @(5360338,  '41b8fa000000', '41b81c010000'),       # the same number in the error text
    @(18602923, '41bdfa000000', '41bd1c010000'),       # probes the renderer looks at
    @(54065804, 'fa000000', '1c010000'),               # probe buffer: 284 entries
    @(54065948, '08000000', '09000000')                # probe mask: 9 words of 32
)

function Get-Sha([string]$path) { if (Test-Path -LiteralPath $path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() } else { 'missing' } }
function Get-ShaOf([byte[]]$bytes) { $s = [Security.Cryptography.SHA256]::Create(); try { -join ($s.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) } finally { $s.Dispose() } }
function ConvertFrom-Hex([string]$hex) { $r = New-Object byte[] ($hex.Length / 2); for ($i = 0; $i -lt $r.Length; $i++) { $r[$i] = [Convert]::ToByte($hex.Substring(2 * $i, 2), 16) }; ,$r }
function Set-Edits([byte[]]$b, $edits, [bool]$turnOn) {
    foreach ($e in $edits) {
        $from = ConvertFrom-Hex $(if ($turnOn) { $e[1] } else { $e[2] }); $to = ConvertFrom-Hex $(if ($turnOn) { $e[2] } else { $e[1] })
        for ($i = 0; $i -lt $from.Length; $i++) { if ($b[$e[0] + $i] -ne $from[$i]) { throw "unexpected byte at $($e[0] + $i)" } }
        [Array]::Copy($to, 0, $b, $e[0], $to.Length)
    }
}
function Find-Bo3 {
    $steams = @()
    if ($Steam) { $steams += $Steam } else {
        foreach ($k in @(@('HKCU:\Software\Valve\Steam', 'SteamPath'), @('HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'InstallPath'))) {
            $v = (Get-ItemProperty -Path $k[0] -ErrorAction SilentlyContinue).($k[1]); if ($v) { $steams += $v }
        }
    }
    $libs = @($steams)
    foreach ($s in $steams) {
        $vdf = Join-Path $s 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) { foreach ($m in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')) { $libs += $m.Groups[1].Value.Replace('\\', '\') } }
    }
    foreach ($l in $libs) { $d = Join-Path $l 'steamapps\common\Call of Duty Black Ops III'; if (Test-Path -LiteralPath (Join-Path $d 'bin\Radiant_modtools.exe')) { return [IO.Path]::GetFullPath($d) } }
    return ''
}

function Set-Radiant([bool]$big, [bool]$more) {
    $exe = Join-Path $script:dir 'bin\Radiant_modtools.exe'
    $bak = Join-Path $script:dir 'bin\Radiant_modtools.stock_backup.exe'          # always the stock file; removed again by "off"
    $tmp = Join-Path $script:dir ('bin\Radiant_modtools.new_' + $PID + '.tmp'); $old = Join-Path $script:dir ('bin\Radiant_modtools.old_' + $PID + '.tmp')
    if (-not (Test-Path -LiteralPath $exe)) {
        if (-not $big -and -not $more -and $KNOWN[(Get-Sha $bak)].name -eq 'stock') { [IO.File]::Move($bak, $exe); Write-Host 'Radiant was missing: the stock copy is back.'; return 0 }
        Write-Host "!! NOT FOUND: $exe"; return 2
    }
    $h = Get-Sha $exe; $now = $KNOWN[$h]
    if (-not $now) { Write-Host '!! NOT CHANGED: this Radiant is not one this tool knows (another version, or changed by something else).'; Write-Host "   $h"; return 3 }
    if ($now.big -eq $big -and $now.probes -eq $more) { Write-Host "Nothing to do. Your Radiant: $($now.name)."; return 0 }
    try { $lock = [IO.File]::Open($exe, 'Open', 'ReadWrite', 'None'); $lock.Close() }          # a running program cannot be opened for writing
    catch {
        if ($_.Exception.InnerException -is [UnauthorizedAccessException]) { Write-Host '!! NOT CHANGED: Windows does not allow writing in that folder. Right-click RadiantPatch.bat and pick "Run as administrator".' }
        else { Write-Host '!! NOT CHANGED: Radiant is open. Close it (and the Launcher''s Light step), then try again.' }
        return 4
    }
    $want = ($KNOWN.GetEnumerator() | Where-Object { $_.Value.big -eq $big -and $_.Value.probes -eq $more }).Key
    try {
        $b = [IO.File]::ReadAllBytes($exe)
        if ($now.big) { Set-Edits $b $EDITS_8K $false }
        if ($now.probes) { Set-Edits $b $EDITS_PROBES $false }
        if ($KNOWN[(Get-ShaOf $b)].name -ne 'stock') { throw 'the stock file could not be worked out' }
        if ($KNOWN[(Get-Sha $bak)].name -ne 'stock') { [IO.File]::WriteAllBytes($bak, $b); if ($KNOWN[(Get-Sha $bak)].name -ne 'stock') { throw 'the stock copy could not be written' } }
        if ($big) { Set-Edits $b $EDITS_8K $true }
        if ($more) { Set-Edits $b $EDITS_PROBES $true }
        [IO.File]::WriteAllBytes($tmp, $b)
        if ((Get-Sha $tmp) -ne $want) { throw 'the new file does not have the expected checksum' }
        [IO.File]::Replace($tmp, $exe, $old)          # one step: there is never a moment without a Radiant
        if ((Get-Sha $exe) -ne $want) { throw 'the installed file does not have the expected checksum' }
    } catch {
        $why = $_.Exception.Message
        if (-not $KNOWN[(Get-Sha $exe)]) { foreach ($c in @($old, $bak, $tmp)) { if ($KNOWN[(Get-Sha $c)]) { [IO.File]::Copy($c, $exe, $true); break } } }          # put back the first good copy there is
        $s = $KNOWN[(Get-Sha $exe)]
        if ($s) { foreach ($c in @($tmp, $old)) { if (Test-Path -LiteralPath $c) { Remove-Item -LiteralPath $c -Force } }; Write-Host "!! FAILED, but your Radiant is there and whole ($($s.name)): $why" }
        else { Write-Host "!! FAILED: $why"; Write-Host '   If Radiant does not open: Steam > Black Ops III - Mod Tools > Properties > Installed Files > Verify. No map is touched.' }
        return 6
    }
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
    if (-not $big -and -not $more) { Remove-Item -LiteralPath $bak -Force; Write-Host 'Done. Your Radiant is the stock one again.' }
    else { Write-Host "Done. Your Radiant: $($KNOWN[$want].name)."; Write-Host 'The stock file is kept beside it: bin\Radiant_modtools.stock_backup.exe' }
    return 0
}

$script:dir = $Bo3.Trim().Trim('"')
if (-not $script:dir) { $script:dir = Find-Bo3 }
if (-not $script:dir -and $Action -eq 'menu') { $script:dir = (Read-Host 'Black Ops 3 was not found. Paste its folder here').Trim().Trim('"') }
if (-not $script:dir) { Write-Host '!! Black Ops 3 was not found. Give its folder: -Bo3 "D:\...\Call of Duty Black Ops III"'; exit 2 }
$given = $script:dir.TrimEnd('\', '/')
$script:dir = [IO.Path]::GetFullPath([IO.Path]::Combine((Get-Location).ProviderPath, $given))
if (-not (Test-Path -LiteralPath $script:dir)) { $script:dir = [IO.Path]::GetFullPath($given) }          # started from a folder with [ ] in its name
$state = $KNOWN[(Get-Sha (Join-Path $script:dir 'bin\Radiant_modtools.exe'))]
$name = if ($state) { $state.name } elseif (Test-Path -LiteralPath (Join-Path $script:dir 'bin\Radiant_modtools.exe')) { 'not known to this tool' } else { 'not found' }

if ($Action -eq 'menu') {
    Write-Host ''; Write-Host '  RADIANT TERRAIN PATCH'; Write-Host "  Black Ops 3:   $script:dir"; Write-Host "  Your Radiant:  $name"; Write-Host ''
    Write-Host '  1   8K pictures'; Write-Host '  2   8K pictures + 284 light probes (advanced)'; Write-Host '  3   Back to stock'; Write-Host ''
    switch ((Read-Host '  Pick 1, 2 or 3 (Enter = change nothing)').Trim()) { '1' { $Action = 'on' } '2' { $Action = 'on'; $Probes = $true } '3' { $Action = 'off' } default { Write-Host '  Nothing was changed.'; exit 0 } }
    Write-Host ''
}
if ($Action -eq 'status') { Write-Host "Your Radiant: $name"; exit 0 }
$code = Set-Radiant ($Action -eq 'on') ($Action -eq 'on' -and [bool]$Probes)
exit $code
