# Steam 创意工坊上传模块（跨 DST mod 项目可复用）
#
# 通过 DST 自带 steam_api64.dll 调用 ISteamUGC（需 Steam 客户端已登录运行）：
#   1. contentfolder = dist/
#   2. changenote    = CHANGELOG.md 最近 N 个版本（默认 1 个；漏发时可传 -ChangelogCount 3）
#   3. tags          = 拉取现有标签并仅替换/追加 version:<X.Y.Z>
#   4. language      = english（更新说明放英文槽位，内容仍为中英双语）
# 不写入 title / description / previewfile / visibility，避免覆盖工坊页面上的人工编辑。

function Get-DstSteamApiDllPath {
    if (-not [string]::IsNullOrWhiteSpace($env:DST_STEAM_API_DLL) -and (Test-Path -LiteralPath $env:DST_STEAM_API_DLL -PathType Leaf)) {
        return $env:DST_STEAM_API_DLL
    }

    $libraryRoots = [System.Collections.Generic.List[string]]::new()
    try {
        $regPath = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction Stop).SteamPath
        if (-not [string]::IsNullOrWhiteSpace($regPath)) {
            $libraryRoots.Add($regPath)
            $libVdf = Join-Path $regPath 'steamapps\libraryfolders.vdf'
            if (Test-Path -LiteralPath $libVdf -PathType Leaf) {
                $vdfText = Get-Content -LiteralPath $libVdf -Raw -Encoding UTF8
                foreach ($m in [regex]::Matches($vdfText, '"path"\s+"([^"]+)"')) {
                    $libraryRoots.Add(($m.Groups[1].Value -replace '\\\\', '\'))
                }
            }
        }
    }
    catch { }

    foreach ($root in ($libraryRoots | Select-Object -Unique)) {
        $candidate = Join-Path $root "steamapps\common\Don't Starve Together\bin64\steam_api64.dll"
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }

    throw "[阻断] 未找到 Don't Starve Together\bin64\steam_api64.dll。可通过环境变量 DST_STEAM_API_DLL 指定路径。"
}

function Get-WorkshopChangeNote {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ChangelogPath,

        [ValidateRange(1, 20)]
        [int]$Count = 1
    )

    $entries = @(Get-ChangelogVersionEntries -ChangelogPath $ChangelogPath -MaxCount $Count)
    if ($entries.Count -eq 0) {
        throw "[阻断] 未能从 CHANGELOG.md 读取到任何版本更新记录: $ChangelogPath"
    }

    $blocks = foreach ($entry in $entries) {
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("v$($entry.Version) ($($entry.Date))")
        if ($entry.ZhItems.Count -gt 0) {
            foreach ($item in $entry.ZhItems) {
                $lines.Add("- $item")
            }
        }
        if ($entry.ZhItems.Count -gt 0 -and $entry.EnItems.Count -gt 0) {
            $lines.Add('---')
        }
        if ($entry.EnItems.Count -gt 0) {
            foreach ($item in $entry.EnItems) {
                $lines.Add("- $item")
            }
        }
        $lines -join "`n"
    }

    return ($blocks -join "`n`n")
}

function Get-DistModVersion {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ModinfoPath
    )

    $content = Get-Content -LiteralPath $ModinfoPath -Raw -Encoding UTF8
    if ($content -match '(?m)^\s*version\s*=\s*["'']([^"'']+)["'']') {
        return $matches[1]
    }
    throw "[阻断] 未能从 $ModinfoPath 解析 version 字段。"
}

function Invoke-WorkshopUpload {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$WorkshopId,

        [ValidateRange(1, 20)]
        [int]$ChangelogCount = 1,

        [string]$SteamAccount,

        [switch]$DryRun
    )

    if ([string]::IsNullOrWhiteSpace($WorkshopId) -or $WorkshopId -notmatch '^\d+$') {
        throw "[阻断] 无效的 WorkshopId: '$WorkshopId'（请在项目 publish.ps1 配置数字 ID）。"
    }

    $distDir = Join-Path $ProjectRoot 'dist'
    $distModinfo = Join-Path $distDir 'modinfo.lua'
    if (-not (Test-Path -LiteralPath $distModinfo -PathType Leaf)) {
        throw "[阻断] 未找到 dist/modinfo.lua，请先完成发布构建: $distModinfo"
    }

    $version = Get-DistModVersion -ModinfoPath $distModinfo
    $changelogPath = Join-Path $ProjectRoot 'CHANGELOG.md'
    $changeNote = Get-WorkshopChangeNote -ChangelogPath $changelogPath -Count $ChangelogCount
    $contentFolder = (Resolve-Path -LiteralPath $distDir).Path
    $steamApiDll = Get-DstSteamApiDllPath

    $python = Get-Command python -ErrorAction SilentlyContinue
    if (-not $python) {
        throw "[阻断] 未找到 python（需要 Python 3 调用 steam_api64.dll）。"
    }

    $tempDir = Join-Path $ProjectRoot 'temp'
    if (-not (Test-Path -LiteralPath $tempDir -PathType Container)) {
        New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
    }
    $noteFile = Join-Path $tempDir "workshop-changenote-$WorkshopId.txt"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($noteFile, $changeNote + "`n", $utf8NoBom)

    $pyScript = Join-Path $PSScriptRoot 'workshop_upload.py'
    $pyArgs = @(
        $pyScript,
        '--steam-api-dll', $steamApiDll,
        '--item-id', $WorkshopId,
        '--version', $version,
        '--content-folder', $contentFolder,
        '--changenote-file', $noteFile,
        '--language', 'english'
    )
    if ($DryRun) {
        $pyArgs += '--dry-run'
    }

    if (-not [string]::IsNullOrWhiteSpace($SteamAccount)) {
        Write-Host "[提示]  当前使用本机已登录 Steam 客户端的 steam_api64.dll 上传，忽略 -SteamAccount 参数。"
    }

    Write-Host "`n[上传]  通过 ISteamUGC 更新工坊条目 $WorkshopId（dist/ + 最近 $ChangelogCount 个版本说明 + version:$version 标签，language=english）..." -ForegroundColor Yellow
    & $python.Source @pyArgs
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        throw "[阻断] 工坊上传失败（exit=$exitCode）。说明文件保留于: $noteFile"
    }

    if (-not $DryRun) {
        Remove-Item -LiteralPath $noteFile -Force -ErrorAction SilentlyContinue
        Write-Host "[完成]  工坊条目 $WorkshopId 上传完成（含 version:$version 标签）！" -ForegroundColor Green
    }
}