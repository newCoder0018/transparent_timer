# Overlay Helper

Bu proje, Windows için ayrı bir `Hatırlatıcı Kedi` overlay yardımcı uygulamasıdır.

## Kullanım

1. Projeyi derleyin:
```powershell
cd windows\overlay_helper
dotnet build -c Release
```

2. Yardımcı uygulamayı çalıştırmak için:
```powershell
dotnet run --project .\OverlayHelper.csproj
```

3. `Başlangıçta çalıştır` kısayolu oluşturmak için:
```powershell
cd windows\overlay_helper
.\install_startup.ps1
```

Eğer derleme çıktısı farklı bir yerde ise, `-ExePath` parametresiyle exe yolunu belirtebilirsiniz:
```powershell
.\install_startup.ps1 -ExePath 'C:\src\hatirlatici_\windows\overlay_helper\bin\Release\net7.0-windows\OverlayHelper.exe'
```

## Komutlar

Helper, Flutter tarafından `127.0.0.1:45678` üzerinden kontrol edilebilir. Gönderilebilecek komutlar:

- `ANIMATE` — kedi hareket eder, ortaya gelir, 2-3 dk uyur, geri döner
- `SHOW` — pencereyi gösterir
- `HIDE` — pencereyi gizler
- `TOGGLE` — görünürlüğü değiştirir
- `PAUSE` — zamanlayıcıyı duraklatır
- `RESUME` — zamanlayıcıyı yeniden başlatır
