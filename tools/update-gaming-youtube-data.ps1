# Rebuilds gaming-youtube-data.html from the clip folders on W:.
# Run it from anywhere:  powershell -ExecutionPolicy Bypass -File tools\update-gaming-youtube-data.ps1
# Then commit and push the updated page.

param(
    [string]$Root = 'W:\YouTube Gaming Clips'
)

$ErrorActionPreference = 'Stop'
$inv = [System.Globalization.CultureInfo]::InvariantCulture
$page = Join-Path (Split-Path $PSScriptRoot -Parent) 'gaming-youtube-data.html'

if (-not (Test-Path -LiteralPath $Root)) { throw "Can't find $Root - is the W: drive connected?" }

function Format-Size([int64]$b) {
    if ($b -ge 1GB) { return ($b / 1GB).ToString('N1', $inv) + ' GB' }
    return ($b / 1MB).ToString('N0', $inv) + ' MB'
}
function Format-Day([datetime]$d) { return $d.ToString('d MMM yyyy', $inv) }

Write-Host "Scanning $Root ..."
$data = Get-ChildItem -LiteralPath $Root -Directory | Sort-Object Name | ForEach-Object {
    Write-Host "  $($_.Name)"
    $files = @(Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Force -ErrorAction SilentlyContinue)
    $newest = $files | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    [pscustomobject]@{
        Name     = $_.Name
        Files    = $files.Count
        Bytes    = [int64](($files | Measure-Object Length -Sum).Sum)
        Modified = if ($newest) { $newest.LastWriteTime.Date } else { $_.LastWriteTime.Date }
    }
}

$totalFiles = ($data | Measure-Object Files -Sum).Sum
$totalBytes = [int64](($data | Measure-Object Bytes -Sum).Sum)
$latest = ($data | Measure-Object Modified -Maximum).Maximum

$rows = foreach ($d in $data) {
@"
        <tr>
            <td>$([System.Net.WebUtility]::HtmlEncode($d.Name))</td>
            <td class="num" data-sort="$($d.Files)">$($d.Files.ToString('N0', $inv))</td>
            <td class="num" data-sort="$($d.Bytes)">$(Format-Size $d.Bytes)</td>
            <td class="num" data-sort="$($d.Modified.ToString('yyyyMMdd'))">$(Format-Day $d.Modified)</td>
        </tr>
"@
}

$total = @"
        <tr class="total">
            <td>Total ($($data.Count)<span class="hide-mobile"> folders</span>)</td>
            <td class="num">$($totalFiles.ToString('N0', $inv))</td>
            <td class="num">$(($totalBytes / 1TB).ToString('N2', $inv)) TB</td>
            <td class="num">$(Format-Day $latest)</td>
        </tr>
"@

$top = @"
---
layout: default
title: ARRIVAL | Gaming Youtube Data
body_class: wide
---

<div class="title-row">
    <h3>
        Gaming Youtube Data
    </h3>
    <p class="updated">
        Last updated: $((Get-Date).ToString('d MMM yyyy, HH:mm', $inv))
    </p>
</div>

<p>
    Folders in $Root. File counts include subfolders. <span class="hide-mobile">Last Modified</span><span class="show-mobile">Date</span> is when the newest file was saved in the folder. Click a column heading to sort, click again to flip. Sizes are as Windows shows them (1 GB = 1024 MB).
</p>

<table class="data">
    <thead>
        <tr>
            <th aria-sort="ascending"><button type="button" data-col="0" data-type="text">Folder Name</button></th>
            <th class="num"><button type="button" data-col="1" data-type="num">Files</button></th>
            <th class="num"><button type="button" data-col="2" data-type="num">Size</button></th>
            <th class="num"><button type="button" data-col="3" data-type="num"><span class="hide-mobile">Last Modified</span><span class="show-mobile">Date</span></button></th>
        </tr>
$total
    </thead>
    <tbody>
$($rows -join "`n")
    </tbody>
    <tfoot>
$total
    </tfoot>
</table>
"@

# The sort script has braces and $ signs, so it is kept literal
$script = @'

<script>
(function () {
    var table = document.querySelector('table.data');
    var body = table.tBodies[0];
    var heads = table.tHead.rows[0].cells;
    table.tHead.addEventListener('click', function (e) {
        var btn = e.target.closest('button');
        if (!btn) return;
        var th = btn.parentNode;
        var col = +btn.dataset.col;
        var num = btn.dataset.type === 'num';
        // first click: names A-Z, numbers biggest/newest first; next click flips it
        var dir = th.getAttribute('aria-sort') === 'ascending' ? 'descending'
                : th.getAttribute('aria-sort') === 'descending' ? 'ascending'
                : (num ? 'descending' : 'ascending');
        var sign = dir === 'ascending' ? 1 : -1;
        var rows = Array.prototype.slice.call(body.rows);
        rows.sort(function (a, b) {
            var x = a.cells[col], y = b.cells[col];
            var r = num ? (+x.dataset.sort - +y.dataset.sort)
                        : x.textContent.localeCompare(y.textContent, undefined, { sensitivity: 'base', numeric: true });
            return r * sign;
        });
        rows.forEach(function (r) { body.appendChild(r); });
        for (var i = 0; i < heads.length; i++) heads[i].removeAttribute('aria-sort');
        th.setAttribute('aria-sort', dir);
    });
})();
</script>
'@

$html = ($top + "`n" + $script + "`n") -replace "`r`n", "`n"
[System.IO.File]::WriteAllText($page, $html, (New-Object System.Text.UTF8Encoding $false))

Write-Host ""
Write-Host "Updated $page"
Write-Host "$($data.Count) folders, $totalFiles files, $(($totalBytes / 1TB).ToString('N2', $inv)) TB, newest $(Format-Day $latest)"
