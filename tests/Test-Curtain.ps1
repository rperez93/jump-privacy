# Windows PowerShell 5.1. Only hidden handles, no session, hotkey, or display changes.
param([string]$Source = (Join-Path $PSScriptRoot '..\src\Curtain.cs'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -Path $Source -ReferencedAssemblies System.Windows.Forms,System.Drawing
Add-Type -Name WindowTest -Namespace Tests -MemberDefinition @'
[DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr window, uint what);
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr window, int index);
'@
# The virtual adapter can have a generic target with a physical connector.
$targets = [Collections.Generic.List[JumpPrivacy.Displays+Target]]::new()
$jump = [Collections.Generic.HashSet[string]]::new()
[void]$jump.Add('virtual')
[void]$jump.Add('clone')
foreach ($name in 'virtual','external','clone','clone') {
  $targets.Add([JumpPrivacy.Displays+Target]@{ Gdi=$name; Physical=$true })
}
[JumpPrivacy.Displays]::ExcludeJumpSources($targets,$jump)
if ($targets[0].Physical -or !$targets[1].Physical -or !$targets[2].Physical -or !$targets[3].Physical) {
  throw 'Virtual adapter exclusion or physical/clone protection failed'
}
'Virtual adapter, physical monitor and cloned source checks passed'
$event = [Threading.EventWaitHandle]::new($false, [Threading.EventResetMode]::ManualReset)
$controller = [JumpPrivacy.Host]::new($event, 0, 0)
$pane = [JumpPrivacy.Pane]::new([Drawing.Rectangle]::new(-32000, -32000, 16, 16))
try {
  $owners = @()
  foreach ($form in $controller, $pane) {
    $hwnd = $form.Handle
    if ($form.Visible) { throw 'Unexpected visible window' }
    if ([Tests.WindowTest]::GetWindow($hwnd, 4) -ne [IntPtr]::Zero) { $owners += $form.GetType().Name }
    $styles = [Tests.WindowTest]::GetWindowLong($hwnd, -20)
    if (($styles -band 0x08040080) -ne 0x08000080) { throw 'Taskbar or activation styles changed' }
  }
  if ($owners.Count) { throw "Hidden owner on $($owners -join ', ')" }
  if (($styles -band 0x80028) -ne 0x80028) { throw 'Missing layered, transparent or topmost style' }
  if ($pane.Affinity -ne [JumpPrivacy.Pane]::WDA_EXCLUDEFROMCAPTURE) { throw 'Capture exclusion unavailable' }
  'Ownerless hidden windows, shell styles and capture exclusion passed'
} finally {
  $pane.Dispose()
  $controller.Dispose()
  $event.Dispose()
}
