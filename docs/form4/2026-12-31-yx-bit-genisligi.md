# Y/X bloğunun doğrulanması ve çıkış bit genişliği seçimi

31 Aralık 2026 · Form 4 için proje notu

Bu aşamada FFT çıkışından gönderilen QPSK sembolünün etkisini kaldıran bloğu Yusuf SystemVerilog ile yazdı. Emre'nin MATLAB modelindeki işlemi temel aldık. Testbench ve Vivado karşılaştırma araçları Codex ile hazırlandı. Y/X için hazır bir bölme IP'si kullanılmadı.

## Testi nasıl yaptık?

Emre'nin `matlab/test_vectors/Y.txt`, `X_ref.txt` ve `H.txt` dosyalarını kullandık. 18 bit, 13 kesir bitli Y girişini ve QPSK'nin iki işaret bitini sabit tutup H çıkışını 16, 18 ve 20 bit olarak denedik. Formül `H = Y*conj(X)/sqrt(2)` şeklinde. Böylece dört QPSK durumunda yalnız toplama, çıkarma ve kaydırma gerekiyor.

Vivado 2023.1'in XSim simülatöründe her aday için 32.768 MATLAB örneği ve 32 sınır durumu bit-bit kontrol edildi. Girişlerde aralıklar, çıkışta beklemeler ve TLAST işareti de test edildi. SQNR, aynı 18 bit Y girişinden yuvarlama öncesinde hesaplanan matematiksel H sonucuna göre ölçüldü. Sınır durumları SQNR hesabının dışında bırakıldı.

| H çıkış genişliği | Kesir biti | SQNR (dB) | Bit-bit test |
|---:|---:|---:|---|
| 16 | 11 | 54,6189 | PASS |
| 18 | 13 | 65,1364 | PASS |
| 20 | 15 | ∞ | PASS |

20 bitlik aday, bu MATLAB örneklerinde Y/X hesabına yeni nicemleme hatası eklemedi. Sınır testleri için doyurma davranışı ayrıca doğrulandı.

## Sentez ve zamanlama sonuçları

Önceki FFT deneyiyle aynı FPGA (`xc7a35tcpg236-1`) ve Vivado 2023.1 kullanıldı. Tek Y/X bloğu out-of-context sentezlendi, yerleştirildi ve yönlendirildi. 100 MHz saat hedefinin yanında giriş ve çıkışta maksimum 1 ns, minimum 0 ns gecikme bütçesi uygulandı.

| Kaynak | 16 bit | 18 bit | 20 bit |
|---|---:|---:|---:|
| Sentez LUT | 251 | 257 | 159 |
| Yerleştirme/yönlendirme sonrası LUT | 250 | 256 | 140 |
| Flip-flop | 40 | 40 | 40 |
| DSP | 0 | 0 | 0 |
| BRAM tile | 0 | 0 | 0 |
| İzole blok WNS (ns) | −1,877 | −1,729 | +1,374 |
| İzole blok WHS (ns) | −0,502 | −0,502 | −0,441 |

İzole blokta fiziksel port bağlantıları ve gerçek sistemin saat ağı henüz tanımlı olmadığından Vivado dış port yolunun zamanlaması hakkında uyarı verdi. Bu yüzden negatif hold değerlerini nihai donanım hatası olarak yorumlamadık. İkinci deneyde Y/X'in önüne ve arkasına test amaçlı register'lar ekleyip dış port yollarını analiz dışında bıraktık. Böylece komşu senkron bloklar arasındaki yollar fiziksel yerleştirme ve yönlendirme ile değerlendirildi. Test amaçlı register'ların kaynakları önceki kaynak tablosuna dahil edilmedi.

| 100 MHz register'dan register'a | 16 bit | 18 bit | 20 bit |
|---|---:|---:|---:|
| WNS (ns) | +0,454 | +0,183 | +3,962 |
| TNS (ns) | 0 | 0 | 0 |
| WHS (ns) | +0,124 | +0,152 | +0,125 |
| THS (ns) | 0 | 0 | 0 |
| En kötü setup yolunun veri gecikmesi (ns) | 9,499 | 9,770 | 5,924 |
| Mantık seviyeleri | 12 | 13 | 7 |
| Zamanlama | PASS | PASS | PASS |

Üç adayın tamamı ikinci deneyde setup ve hold koşullarını sağladı. Yine de bu sonuçlar tümleşik FPGA tasarımının zamanlama garantisi değildir.

## Tasarım kararı

Bu blok için **20 bit, 15 kesir bitli H çıkışı** tercih ediliyor. 18 bite göre sentezde 98 LUT daha az kullanıyor (yaklaşık %38 azalma), aynı sayıda yazmaç kullanıyor ve 100 MHz hedefinde yaklaşık 3,8 ns daha fazla setup payı bırakıyor. Bunun sebebi, bu genişlikte çıkış ölçeklemesinin bir bit sola kaydırılması. Sağa kaydırma için gereken işaretli yuvarlama aritmetiği ortadan kalkıyor. 20 bit ayrıca mevcut 18 bitlik Y girişinden gelen bilginin tamamını koruyor (gözlenen senaryoda).

Emre'nin mevcut `H.txt` ve `Hw.txt` dosyaları 18 bitlik ara hesaplara dayanıyor. İlk entegrasyonda Y/X için 20 bit kullanmak, Hann girişini 20 bit olarak doğrulamayı gerektiriyor. Hann çıkışında yeniden 18 bite dönebilme ihtimalini kendi kaynak ve zamanlama testlerinde değerlendireceğiz. Bu şekilde 40 bit I/Q verisini bütün radar tamponunda tutma zorunluluğu oluşmayabilir. 20 bit seçimi blok seviyesindeki karardır. Sonraki aşamalara taşınacak kesin genişlik ve tüm sistemin bit-bit referansı entegrasyon sırasında yeniden ölçülmelidir.

## Tekrar üretim ve kanıtlar

`vivado/yx_test/run_yx_synthesis.tcl` ile bağımsız kaynak ve zamanlama, `run_yx_timing_harness.tcl` ile register'dan register'a zamanlama ve `tb_yx.sv` ile sayısal simülasyon tekrarlanabilir. Bu klasördeki `yx-evidence/` altında ölçüm sonuçları ve Vivado raporları saklanmıştır.
