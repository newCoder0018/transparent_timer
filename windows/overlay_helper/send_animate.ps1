$serverHost = '127.0.0.1'
$serverPort = 45678
try {
    $client = New-Object System.Net.Sockets.TcpClient($serverHost, $serverPort)
    $stream = $client.GetStream()
    $writer = New-Object System.IO.StreamWriter($stream)
    $writer.WriteLine('ANIMATE')
    $writer.Flush()
    $writer.Close()
    $stream.Close()
    $client.Close()
    Write-Host 'ANIMATE komutu gönderildi.' -ForegroundColor Green
} catch {
    Write-Host 'Hata: helper çalışmıyor veya port 45678 erişilemiyor.' -ForegroundColor Red
}
