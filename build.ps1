$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$root=Split-Path (Split-Path (Get-Command flutter.bat).Source)
$engine="$root\bin\cache\artifacts\engine\windows-x64-release"
$out="$PSScriptRoot\build\DrinkWaterCat"
New-Item -ItemType Directory -Force "$out\data" | Out-Null
& flutter.bat assemble --output=build/bundle -dTargetPlatform=windows-x64 -dBuildMode=release "-dTargetFile=lib/main.dart" release_bundle_windows-x64_assets
if($LASTEXITCODE){throw 'Flutter build failed'}
Copy-Item build\bundle\flutter_assets "$out\data" -Recurse -Force
Copy-Item build\bundle\windows\app.so "$out\data" -Force
Copy-Item "$engine\flutter_windows.dll" $out -Force
Copy-Item "$root\bin\cache\artifacts\engine\windows-x64\icudtl.dat" "$out\data" -Force
Copy-Item art\poses.png,art\between.png,art\idle.png,art\return.png,art\plain.png,art\bowl.png "$out\data" -Force
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /platform:x64 /target:winexe /optimize+ /win32icon:host\cat.ico "/out:$out\DrinkWaterCat.exe" host\Cat.cs host\Pet.cs host\WholeCat.cs
if($LASTEXITCODE){throw 'Host build failed'}














