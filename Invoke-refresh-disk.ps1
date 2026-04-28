$__extractedFunctionName = 'refresh-disk'
$__extractedCommandName = 'refresh-disk'
$__extractedScriptPath = $PSCommandPath
$__extractedArgs = @($args)
if ($__extractedArgs -contains '-SelfTest') {
    [pscustomobject]@{
        Function = $__extractedFunctionName
        Command = $__extractedCommandName
        Script = $__extractedScriptPath
        Exists = [bool](Test-Path -LiteralPath $__extractedScriptPath)
        Mode = 'SelfTest'
    } | ConvertTo-Json -Compress
    return
}

function refresh-disk {
    Write-Host "=== FORCING DISK SPACE REFRESH ===" -ForegroundColor Cyan

    # 1. Force NTFS flush
    Write-Host "Flushing NTFS volume..." -ForegroundColor Yellow
    fsutil volume flush C: 2>$null

    # 2. Flush filesystem buffers
    [System.GC]::Collect()
    [System.GC]::WaitForPendingFinalizers()

    # 3. Notify open Explorer windows without compiling a temporary C# type.
    Write-Host "Notifying shell..." -ForegroundColor Yellow
    try {
        $shell = New-Object -ComObject Shell.Application
        foreach ($window in @($shell.Windows())) {
            try { $window.Refresh() } catch {}
        }
    } catch {
        Write-Host "Shell refresh skipped: $($_.Exception.Message)" -ForegroundColor DarkGray
    } finally {
        if ($shell) {
            [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
        }
    }

    # 4. Restart Explorer
    Write-Host "Restarting Explorer..." -ForegroundColor Yellow
    Stop-Process -Name explorer -Force -EA SilentlyContinue
    Start-Sleep -Milliseconds 500
    Start-Process explorer.exe
    Start-Sleep -Seconds 1

    # 5. Get ACCURATE disk space from fsutil (bypasses WMI caching issues)
    Write-Host ""
    Write-Host "=== DISK SPACE (from fsutil - most accurate) ===" -ForegroundColor Green
    $fsOutput = fsutil volume diskfree C: 2>$null
    $totalBytes = $null
    $freeBytes = $null
    $usedBytes = $null

    foreach ($line in @($fsOutput)) {
        if (-not $totalBytes -and $line -match '^\s*Total bytes\s*:\s*([\d,]+)') {
            $totalBytes = [long](($Matches[1]) -replace ',','')
            continue
        }

        if (-not $freeBytes -and $line -match '^\s*Total free bytes\s*:\s*([\d,]+)') {
            $freeBytes = [long](($Matches[1]) -replace ',','')
            continue
        }

        if (-not $usedBytes -and $line -match '^\s*Used bytes\s*:\s*([\d,]+)') {
            $usedBytes = [long](($Matches[1]) -replace ',','')
        }
    }

    if (($null -eq $totalBytes) -or ($null -eq $freeBytes)) {
        Write-Host "Unable to parse fsutil disk space output." -ForegroundColor Red
        return
    }

    if ($null -eq $usedBytes) {
        $usedBytes = $totalBytes - $freeBytes
    }

    $total = [math]::Round($totalBytes/1GB,1)
    $free = [math]::Round($freeBytes/1GB,1)
    $used = [math]::Round($usedBytes/1GB,1)
    $pct = [math]::Round(($freeBytes/$totalBytes)*100,1)

    Write-Host "C: Total: ${total}GB | Used: ${used}GB | Free: ${free}GB | Free: ${pct}%" -ForegroundColor White

    # Also show Windows API value for comparison
    $di = [System.IO.DriveInfo]::new("C")
    $apiFree = [math]::Round($di.TotalFreeSpace/1GB,1)
    $apiUsed = [math]::Round(($di.TotalSize - $di.TotalFreeSpace)/1GB,1)
    Write-Host "(Windows API reports: Used: ${apiUsed}GB | Free: ${apiFree}GB)" -ForegroundColor DarkGray
}

& $__extractedCommandName @__extractedArgs