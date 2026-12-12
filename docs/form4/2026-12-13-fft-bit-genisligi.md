# FPGA’da ilk FFT testi ve 16 bit kararı

13 Aralık 2026 · Form 4 için proje notu

MATLAB’da OFDM alıcısı, CP’yi çıkardıktan sonra her sembole 256 noktalı FFT uyguluyor. Şimdi bu adımı Vivado’da tek başına denedik. Aynı örnekleri MATLAB ve Vivado’ya verip çıktıların birbirine ne kadar yakın olduğuna baktık. Ardından farklı bit genişliklerinin FPGA’da ne kadar kaynak kullandığını ölçtük.

FFT bloğu için Vivado’nun IP kataloğundaki hazır Xilinx FFT IP’sini kullandık. FFT çekirdeğini sıfırdan tasarlamadık. Projede çekirdeğin ayarlarını seçtik, SystemVerilog testbench’ini yazdık ve sonuçları MATLAB referansıyla doğruladık.

İlk entegrasyonda **I ve Q için ayrı ayrı 16 bit** kullanacağız. 10 bit de denediğimiz hata sınırını geçti. 16 bit ise daha hassas sonuç verdi ve FFT bloğunda 12 bite göre yalnızca 51 ek LUT ve 1 ek DSP kullandı. Bu seçimi ilk FFT için yaptık. Tüm alıcı zincirini kurunca genişliğin bellek kullanımına, zamanlamaya ve mesafe–hız sonucuna etkisini yeniden değerlendireceğiz.

## Testi nasıl yaptık?

Her biri 256 örneklik yedi gürültüsüz blok kullandık. Darbe, sabit değer ve iki tonla FFT’nin temel davranışına baktık. Ardından üç OFDM örneği denedik. Bunlardan biri doğrudan verici çıkışı, biri iki örnek gecikmeli, diğeri üç örnek gecikmeli ve 1085 Hz Doppler’liydi.

SystemVerilog testbench, her bloğun sonunda `TLAST` işaretinin doğru yerde geldiğini ve bütün çıktıların ulaştığını kontrol etti. 16 bitlik simülasyon 1.792 örnekle bu kontrolden geçti. Sonra `check_fft_result` ile Vivado’nun hesabını kontrol ettik. MATLAB’a **Vivado’ya verdiğimiz aynı yuvarlanmış örnekleri** girdik ve `double` FFT çıktısıyla karşılaştırdık. Böylece burada ölçtüğümüz fark, FFT işleminin eklediği hatayı gösteriyor. SQNR ne kadar yüksekse sonuç MATLAB’a o kadar yakın. Tablodaki `∞`, iki çıktının birebir eşleştiği anlamına geliyor. Bu deneyde geçme sınırı olarak 40 dB kullandık.

Deneyi tekrarlamak için kullanılan ayarlar şunlar. Vivado 2023.1, `xc7a35tcpg236-1`, FFT IP v9.1, 256 noktalı ileri FFT, Radix-2 Burst, doğal çıkış sırası, ölçeklemesiz sabit nokta, convergent rounding ve 16 bit faz katsayıları. Seçtiğimiz 16 bit girişte 15 kesir biti var. FFT çıkışında bileşen başına 25 bit kullanılıyor ve 15 kesir biti korunuyor.

## Bit sayısı azalınca ne değişti?

| Senaryo — FFT SQNR (dB) | 8 bit | 10 bit | 12 bit | 16 bit |
|---|---:|---:|---:|---:|
| Darbe | ∞ | ∞ | ∞ | ∞ |
| DC | ∞ | ∞ | ∞ | ∞ |
| +7 ton | 50,466 | 61,830 | 73,874 | 92,573 |
| −11 ton | 50,174 | 61,883 | 74,621 | 94,391 |
| OFDM | 33,366 | 45,772 | 57,136 | 81,054 |
| Gecikmeli OFDM | 33,719 | 46,309 | 57,565 | 81,009 |
| Gecikmeli ve Doppler’li OFDM | 33,202 | 45,526 | 57,575 | 81,454 |
| 40 dB sınırını geçen senaryo | 4/7 | 7/7 | 7/7 | 7/7 |
| Tüm senaryolardaki en büyük mutlak hata | 0,060916 | 0,016561 | 0,003984 | 0,000794 |

8 bit darbe, DC ve ton testlerini geçti, üç OFDM testinde ise 40 dB’nin altında kaldı. Bütün testleri geçen en küçük ölçülmüş genişlik 10 bit oldu. 14 bit için simülasyon ve sentez sonucu kaydetmedik.

Örnekleri FFT’ye vermeden önce seçtiğimiz bit sayısına yuvarlıyoruz. Bu adımın hatasını da `prepare_fft_test` ile ölçtük. Yedi senaryonun toplamında giriş SQNR’si 10 bitte **48,32 dB**, 12 bitte **59,92 dB** çıktı. İkisinde de temsil aralığını aşıp kırpılan I/Q bileşeni olmadı. Giriş yuvarlamasıyla FFT hesabının toplam etkisini görmek için Vivado çıkışını, yuvarlanmamış girişin MATLAB FFT’siyle doğrudan karşılaştıracağız.

## 16 bitin FPGA maliyeti ne oldu?

| Kaynak | FPGA kapasitesi | 10 bit | 12 bit | 16 bit | 16 bit − 12 bit |
|---|---:|---:|---:|---:|---:|
| Slice LUT | 20.800 | 692 | 732 | 783 | +51 |
| Flip-flop | 41.600 | 1.300 | 1.394 | 1.339 | −55 |
| DSP48E1 | 90 | 3 | 3 | 4 | +1 |
| BRAM tile | 50 | 2,5 | 2,5 | 2,5 | 0 |

En kötü test sonucuna baktığımızda SQNR, 10 bitten 12 bite geçince **11,61 dB**, 12 bitten 16 bite geçince **23,87 dB** yükseldi. 16 bit FFT’nin BRAM kullanımı 12 bitle aynı kaldı. Flip-flop sayısı 55 azaldı. Sentez raporu bu azalmanın nedenini göstermiyor.

Sentez tablosu tek FFT bloğuna ait. 12 bit girişte FFT çıkışı I ve Q başına 21 bit, 16 bit girişte 25 bit. Aradaki 4 bit, sonraki bloklar ve bir frame’i tutan bellek için de yer gerektirebilir. Sırada Emre’nin `receiver.m` dosyasındaki `H_grid = Y_grid ./ X_grid` işlemi var. Bu blokta her FFT çıktısını, aynı alt taşıyıcıda gönderdiğimiz QPSK sembolüyle eşleştirip veri sembolünün etkisini kaldıracağız. Sonucu mesafe IFFT’sine bağlamadan önce MATLAB çıktısıyla karşılaştıracağız.

## Kaynak kayıtları

- Senaryo bazında tam hassasiyetli MATLAB tabloları, bu klasördeki `fft-evidence/metrics_w*.csv` dosyalarında.
- Vivado sentez çıktıları, aynı kanıt klasöründeki `utilization_w*.rpt` dosyalarında. Yerel bilgisayar adı satırı kopyalardan çıkarıldı.
- Yeniden üretim için `matlab/prepare_fft_test.m`, `matlab/check_fft_result.m` ve `vivado/fft_test/` altındaki SystemVerilog testbench, Tcl yapılandırması ve giriş vektörleri kullanılabilir.
