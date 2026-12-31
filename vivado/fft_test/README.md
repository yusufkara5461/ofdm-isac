# İlk FFT doğrulaması

Bu deney CP'si çıkarılmış 256 karmaşık örneği AMD FFT IP ile işler. SystemVerilog testbench AXI valid/ready el sıkışmasını, TLAST ve örnek sayısını denetler, çıkışları kaydeder. MATLAB kontrolü sayısal doğruluğu ölçer.

## Çalıştırma

1. MATLAB Current Folder olarak deponun `matlab` klasörünü seçin. `prepare_fft_test(16)` çalıştırın. Hazır `input_w*.txt` dosyaları da aynı deterministik senaryoları içerir ve doğrudan kullanılabilir.
2. Vivado Tcl Console içinde `set FFT_W 16` ardından `source C:/.../ofdm-isac/vivado/fft_test/create_project.tcl` çalıştırın. Dosyanın gerçek mutlak yolunu kullanın. Script projeyi, IP'yi ve simülasyonu oluşturur. Script aynı genişlikteki mevcut projeyi yeniden açabilir. Source komutunu açık başka bir proje bulunmayan Vivado oturumunda kullanın.
3. Simülasyon sonunda `PROTOCOL PASS` ve 1792 çıktı beklenir. Bu mesaj aktarım denetimidir. Sayısal kabul için MATLAB'da `check_fft_result(16)` çalıştırın.
4. `vectors/output_w16.txt` I ve Q tam sayılarını içerir. `metrics_w16.csv` her senaryo için SQNR ve maksimum karmaşık hatayı içerir.

## Sabit IP ayarları

FFT uzunluğu 256, tek kanal, sabit uzunluk, Radix-2 Burst I/O, Fixed Point, unscaled, convergent rounding, natural order, nonrealtime, aktif-düşük reset. İleri FFT için config byte 0x01. Twiddle genişliği 16 bit. Saat testbench'te 100 MHz.

Başlangıç hedefi XC7A35T CPG236 -1 olarak seçildi. Form 3 FPGA ailesini belirtiyor; paket ve hız sınıfını kendi kartınıza göre `set FPGA_PART ...` ile source öncesi değiştirin. Bu seçim pin ataması veya kart üzerinde çalışma doğrulaması sağlamaz.

W giriş bit sayısı, F=W-1 kesir biti. Unscaled FFT çıkışı W+9 bit ve F kesir bitidir. 16 bit için giriş Q1.15, çıkış işaret dahil 10 tam sayı ve 15 kesir bitidir. MATLAB referansı `fft(x)` kullanır, 256'ya bölmez.

AXI bileşenleri byte sınırına pad edilir. I alt slotta, Q üst slottadır. 16 bit giriş 32 bit AXI, 25 bit çıkış bileşen başına 32 bit slotla 64 bit AXI'dır. İşaret çözümü gerçek 25 bit üzerinden yapılır. Negatif frekans testi sıralama ve FFT yönü hatalarını yakalamaya yardımcı olur.

## Senaryolar

Her biri 256 örneklik yedi frame kullanılır: darbe, DC, +7 frekans hücresi, -11 frekans hücresi, deterministik QPSK-OFDM, iki örnek gecikmeli OFDM, üç örnek gecikme ve 1085 Hz Doppler. Döngüsel kaydırma, CP içinde kalan gecikmenin CP sonrası karşılığını modeller. Bu ilk blok deneyinde kanal gürültüsü eklenmez.

Hazır vektörler Python standart kütüphanesiyle aynı matematiksel tanımlardan üretildi. MATLAB fonksiyonu bunları yeniden üretir ve nicemlenmiş girişin FFT referansını kaydeder. Her iki yolda FFT doğrulamasının esas girdisi diskteki tam sayı dosyasıdır.

## Bit genişliği nasıl seçilir?

Her W=8,10,12,14,16 için prepare_fft_test(W), aynı W ile Vivado projesi ve check_fft_result(W) çalıştırın. MATLAB kontrolü her frame için varsayılan 40 dB SQNR ister. Bu geçici mühendislik hedefidir, Form 3'te kararlaştırılmış bir kabul sınırı değildir. Gerekirse ikinci argümanla değiştirin. Küçük DC/darbe gibi tam temsil edilen durumlar çok yüksek SQNR verebilir.

Üreticinin yazdığı giriş SQNR'si, orijinal sinyale göre giriş nicemlemesini ölçer. Kontrolün SQNR'si, aynı nicemlenmiş girişin ideal FFT'sine göre IP aritmetiğini ölçer. Her ikisini birlikte değerlendirin. Dosya bazındaki en kötü senaryoyu da inceleyin.

Vivado'da her IP için Out-of-Context Synthesis çalıştırıp LUT, FF, DSP, BRAM ve zamanlama sonuçlarını kaydedin. Aynı saat ve mimariyi kullanın. Sonraki aşamada gerçek kart ve tüm tasarımla implementation sonuçlarıyla tekrar doğrulayın.

| W | Giriş SQNR | En düşük FFT SQNR | Maks. hata | LUT | FF | DSP | BRAM | Zamanlama |
|---|---|---|---|---|---|---|---|---|
| 8 | | | | | | | | |
| 10 | | | | | | | | |
| 12 | | | | | | | | |
| 14 | | | | | | | | |
| 16 | | | | | | | | |

Optimum seçim, belirlediğiniz hata ve zamanlama sınırlarını geçen adaylar içinden kaynak/gecikme ihtiyacınıza en uygun olandır. Daha az bit her zaman daha az DSP veya BRAM anlamına gelmez. İlk karşılaştırmada twiddle genişliği 16 bit sabittir; daha sonra bunu ayrı bir değişken olarak değerlendirin.

Unscaled başlangıç tasarımı aritmetik büyümeyi çıkış genişliğinde taşır. Scaled tasarıma geçmek, ölçek planını, çıkış formatını ve MATLAB referansını birlikte değiştirmeyi gerektirir. Bu sette sayısal hata toleransı kullanılır. Bit-bit eşleşme için AMD bit-accurate C/MEX modeli kullanılmalıdır. Sadece bu yedi FFT testinden tüm radar zincirinin minimum bit genişliği çıkarılamaz; son seçim Range-Doppler ve hedef kestirim testleriyle doğrulanır.

## Doğrulama durumu

Yusuf, Vivado 2023.1 ve MATLAB'da 8, 10, 12 ve 16 bit adaylarını test etti. 10, 12 ve 16 bit adayları, aynı nicemlenmiş girişin FFT referansına göre 40 dB SQNR sınırını yedi senaryoda da geçti. Bu ölçüm FFT aritmetiğinin ek hatasını içeriyor. Giriş nicemlemesi de hesaba katıldığında 10 bit OFDM girdisi için toplam SQNR'nin yaklaşık 37 dB olduğu proje logunda bildirildi. Sentez kaynakları ve FFT hassasiyeti birlikte değerlendirilerek ilk FFT için 16 bit giriş seçildi. Fiziksel FPGA kartı üzerinde doğrulama ve FFT zamanlama testi henüz yapılmadı. Ölçümler ve kararın gerekçesi [Form 4 FFT raporunda](../../docs/form4/2026-12-13-fft-bit-genisligi.md) yer alıyor.

Kaynak: AMD PG109 https://docs.amd.com/r/en-US/pg109-xfft/Information-Tabs ve https://docs.amd.com/r/en-US/pg109-xfft/FFTs-with-Fixed-Point-Interface
