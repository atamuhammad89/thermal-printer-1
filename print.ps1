param(
  [Parameter(Mandatory=$true)][string]$PrinterName,
  [Parameter(Mandatory=$true)][string]$B64
)

function JsonOut($obj, $exitCode=0) {
  $obj | ConvertTo-Json -Compress
  exit $exitCode
}

# 1) Check printer
try {
  $p = Get-Printer -Name $PrinterName -ErrorAction Stop
} catch {
  JsonOut @{
    success = $false
    code = "PRINTER_NOT_FOUND"
    message = "Printer not found in Windows"
    state = @{ name = $PrinterName; found = $false }
  } 2
}

$workOffline = $false
try { $workOffline = [bool]$p.WorkOffline } catch {}

$state = @{
  found = $true
  name = $p.Name
  driverName = "$($p.DriverName)"
  portName = "$($p.PortName)"
  workOffline = $workOffline
  printerStatus = "$($p.PrinterStatus)"
}

if ($workOffline -eq $true) {
  JsonOut @{
    success = $false
    code = "PRINTER_OFFLINE"
    message = "Printer WorkOffline is true"
    state = $state
  } 3
}

# 2) RAW print using WritePrinter
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public class RawPrinterHelper {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
  public class DOCINFOA {
    [MarshalAs(UnmanagedType.LPStr)] public string pDocName;
    [MarshalAs(UnmanagedType.LPStr)] public string pOutputFile;
    [MarshalAs(UnmanagedType.LPStr)] public string pDataType;
  }

  [DllImport("winspool.Drv", EntryPoint="OpenPrinterA", SetLastError=true, CharSet=CharSet.Ansi)]
  public static extern bool OpenPrinter(string szPrinter, out IntPtr hPrinter, IntPtr pd);

  [DllImport("winspool.Drv", EntryPoint="ClosePrinter", SetLastError=true)]
  public static extern bool ClosePrinter(IntPtr hPrinter);

  [DllImport("winspool.Drv", EntryPoint="StartDocPrinterA", SetLastError=true, CharSet=CharSet.Ansi)]
  public static extern bool StartDocPrinter(IntPtr hPrinter, int level, [In] DOCINFOA di);

  [DllImport("winspool.Drv", EntryPoint="EndDocPrinter", SetLastError=true)]
  public static extern bool EndDocPrinter(IntPtr hPrinter);

  [DllImport("winspool.Drv", EntryPoint="StartPagePrinter", SetLastError=true)]
  public static extern bool StartPagePrinter(IntPtr hPrinter);

  [DllImport("winspool.Drv", EntryPoint="EndPagePrinter", SetLastError=true)]
  public static extern bool EndPagePrinter(IntPtr hPrinter);

  [DllImport("winspool.Drv", EntryPoint="WritePrinter", SetLastError=true)]
  public static extern bool WritePrinter(IntPtr hPrinter, IntPtr pBytes, int dwCount, out int dwWritten);

  public static int LastError = 0;

  public static bool SendBytesToPrinter(string printerName, byte[] bytes) {
    IntPtr hPrinter;
    if (!OpenPrinter(printerName, out hPrinter, IntPtr.Zero)) { LastError = Marshal.GetLastWin32Error(); return false; }

    var di = new DOCINFOA();
    di.pDocName = "n8n-receipt";
    di.pDataType = "RAW";

    bool ok = StartDocPrinter(hPrinter, 1, di);
    if (!ok) { LastError = Marshal.GetLastWin32Error(); ClosePrinter(hPrinter); return false; }

    ok = StartPagePrinter(hPrinter);
    if (!ok) { LastError = Marshal.GetLastWin32Error(); EndDocPrinter(hPrinter); ClosePrinter(hPrinter); return false; }

    IntPtr p = Marshal.AllocCoTaskMem(bytes.Length);
    Marshal.Copy(bytes, 0, p, bytes.Length);

    int written;
    ok = WritePrinter(hPrinter, p, bytes.Length, out written);
    if (!ok) { LastError = Marshal.GetLastWin32Error(); }

    Marshal.FreeCoTaskMem(p);
    EndPagePrinter(hPrinter);
    EndDocPrinter(hPrinter);
    ClosePrinter(hPrinter);

    return ok;
  }
}
"@

$bytes = [System.Convert]::FromBase64String($B64)
$ok = [RawPrinterHelper]::SendBytesToPrinter($PrinterName, $bytes)

if (-not $ok) {
  $err = [RawPrinterHelper]::LastError
  JsonOut @{
    success = $false
    code = "PRINT_FAILED"
    message = "WritePrinter failed (queued not accepted). Win32Error=$err"
    win32_error = $err
    state = $state
  } 10
}

# 3) Queue verification (detect printer off / stuck jobs)
Start-Sleep -Seconds 2

try {
  $jobs = Get-PrintJob -PrinterName $PrinterName -ErrorAction Stop
} catch {
  # If print queue can't be read, still return queued OK
  JsonOut @{
    success = $true
    code = "PRINT_QUEUED"
    message = "Printed (queued). Cannot read print queue to verify."
    state = $state
  } 0
}

# If ANY jobs exist, treat as printer offline / stuck (for your use-case)
if ($jobs.Count -gt 0) {
  $jobInfo = $jobs | Select-Object -First 3 | ForEach-Object {
    @{
      id = $_.ID
      name = $_.Name
      jobStatus = "$($_.JobStatus)"
      submittedTime = "$($_.SubmittedTime)"
    }
  }

  JsonOut @{
    success = $false
    code = "PRINTER_OFFLINE_OR_QUEUE"
    message = "Print job is stuck in queue (printer may be OFF or out of paper)."
    state = $state
    queue = $jobInfo
  } 20
}

# Queue is empty -> assume printed OK
JsonOut @{
  success = $true
  code = "PRINT_OK"
  message = "Printed successfully (queue cleared)."
  state = $state
} 0
