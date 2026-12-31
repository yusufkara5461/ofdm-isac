# Y/X bloğu — RTL ve doğrulama

Bu deney, önceki FFT bloğunun 18 bite daraltılmış çıkışını alır ve her alt taşıyıcıdaki gönderilmiş QPSK sembolünün etkisini giderir. RTL'yi Yusuf yazdı. Testbench ile 16, 18 ve 20 bit seçeneklerinin tamamı doğrulandı. Sentez ve zamanlama sonuçlarına göre ilk entegrasyonda 20 bit çıkış seçildi. Simülasyon ve sentez ölçümlerini [Form 4 Y/X raporunda](../../docs/form4/2026-12-31-yx-bit-genisligi.md) bulabilirsiniz.

## Aritmetik sözleşme

Giriş `Y = a + jb`, Emre'nin `Y.txt` tam sayılarındaki gibi I/Q başına işaretli 18 bit, 13 kesir biti. Gerçek değer tam sayının 8192'ye bölümüdür. `X = (sI + j sQ)/sqrt(2)` ve `sI`, `sQ` yalnızca +1 veya -1 olabilir. Emre'nin `radar_chain.m` modeli `H = Y * conj(X) / sqrt(2)` sabit ölçekli sonucunu kullanıyor.

- I toplamı `A = a*sI + b*sQ`
- Q toplamı `B = b*sI - a*sQ`
- Gerçek H, `(A+jB)/2/8192` değeridir.

Her toplamı **20 bit işaretli** bir ara değerde oluştur. Örneğin iki negatif minimum giriş ters işaretle toplanırsa +262144 oluşur, 19 bitlik işaretli aralığı aşar. İşareti değiştirmeden önce girdileri genişlet. İşaret seçimi ve toplama ile çarpma/bölme çekirdeğine gerek kalmaz.

`H_W` parametresi 16, 18 veya 20. Çıkışın gerçek aralığı her durumda [-16,16), kesir bitleri `H_W-5`. Tam sayı çıktısı, A ve B'nin `2^(H_W-19)` ile ölçeklenmesi, en yakına yuvarlanması (tam yarımda sıfırdan uzağa) ve işaretli çıkış aralığına doyurulması ile elde edilir.

| H_W | Kesir biti | A ve B üzerindeki işlem |
|---:|---:|---|
| 16 | 11 | 3 bit sağa, yuvarla |
| 18 | 13 | 1 bit sağa, yuvarla |
| 20 | 15 | 1 bit sola |

Örneğin 18 bitte +3/2 → +2 ve -3/2 → -2. Sonuç çıkış aralığını aşarsa ilgili üst/alt sınıra doyur. Sağa kaydırma tek başına MATLAB `round` ile aynı davranışı vermez. 20 bit aday, 18 bitlik Y girişinde bulunan bilgiyle sınırlı; yalnızca Y/X işlemindeki ek yuvarlamayı azaltır.

Önceki FFT IP'si 25 bit / 15 kesir biti çıkarıyor. Ayrı daraltma bloğu 2 bit sağa yuvarlama ve 18 bit doyum ile Emre'nin Y formatını üretmeli. Bu deney Y.txt ile doğrudan 18 bitlik Y girişinden başlar.

## Modül portları

Dosya `yx_compensator.sv`, modül `yx_compensator`, parametre `parameter integer H_W = 18`.

| Port | Yön | Biçim / anlam |
|---|---|---|
| clk | giriş | 1 bit, yükselen kenar |
| rst_n | giriş | 1 bit, aktif düşük reset |
| s_valid | giriş | Y ve QPSK işaretleri geçerli |
| s_ready | çıkış | Girdi kabul edilebilir |
| s_last | giriş | OFDM sembolünün son örneği |
| y_i, y_q | giriş | `signed [17:0]` |
| x_i_neg, x_q_neg | giriş | 0 → +1, 1 → -1 |
| m_valid | çıkış | Sonuç geçerli |
| m_ready | giriş | Sonuç tüketilebilir |
| m_last | çıkış | İlgili s_last değeri |
| h_i, h_q | çıkış | `signed [H_W-1:0]` |

`valid && ready` olduğunda yükselen kenarda veri aktarılır. Çıkışta `m_valid=1` ve `m_ready=0` ise sonuç ve m_last sabit kalmalı. Sıralama korunmalı. Sabit gecikme zorunlu değil; en basit çözüm bir sonuç yazmacı ve valid biti. Reset sonrası çıkış valid temizlenmiş olmalı.

## Vivado'da test

1. `yx_compensator.sv` ve `tb_yx.sv` dosyalarının bu klasörde bulunduğunu kontrol et.
2. Boş bir Vivado oturumunda Tcl Console'a `set H_W 18` ve `source C:/.../ofdm-isac/vivado/yx_test/run_yx_test.tcl` yaz. Kaynak dosyanın gerçek tam yolunu kullan.
3. `run all` ile gerekirse testi tamamla. 32.768 Emre örneği ve 32 yönlendirilmiş sınır testi bit-bit kontrol edilir. Testbench ayrıca gecikmeleri, backpressure ve TLAST'ı kontrol eder. Emre'nin dosyaları 18 bit için doğrudan referanstır. 16/20 bit için aynı Y girişinden ayrı referans hesaplanır.
4. `PASS: 32768 MATLAB samples + 32 corner samples, all bit-exact` ve SQNR mesajını bekle. 16 ve 20 için ayrı Vivado oturumunda `H_W` değerini değiştirip aynı komutu çalıştır.
5. Her genişlikte Synthesis → Report Utilization ile LUT, FF, DSP, BRAM değerlerini kaydet. Aynı saat için zamanlama karşılaştırması yapacaksan 100 MHz (10 ns) saat kısıtı ekle.

Testbench'in SQNR'si, aynı 18 bit Y girişinden hesaplanan yuvarlanmamış H ile gerçek çıkışı karşılaştırır. Sınır testleri SQNR sonucuna katılmaz, ayrı bit doğruluğu kontrolüne tabidir. Bu test, tüm radar haritasının SQNR'sini ölçmez.

## Sentez ve zamanlama karşılaştırması

`run_yx_synthesis.tcl`, aynı FPGA üzerinde üç aday için bağımsız sentez, yerleştirme ve yönlendirme yapar. Saat periyodu 10 ns, giriş ve çıkış için maksimum gecikme bütçesi 1 ns ve minimum gecikme 0 ns. Raporlar `build_sweep/w16`, `w18` ve `w20` klasörlerine yazılır. İzole blokta dış portların fiziksel bağlantıları ve gerçek sistemin saat ağacı bilinmediğinden bu zamanlama bir ön değerlendirmedir.

`run_yx_timing_harness.tcl` aynı üç adayı giriş ve çıkışlarına test amaçlı register'lar ekleyerek karşılaştırır. Test devresinin dış bağlantıları zamanlama analizinden çıkarılır. Y/X bloğu ile komşu register'lar arasındaki yollar 100 MHz için gerçek yerleştirme ve yönlendirme üzerinden ölçülür. Bu ölçümün kaynak sayısı yalnız Y/X bloğunu temsil etmediğinden kaynak karşılaştırmasında ilk script'in sentez raporları kullanılır. RTL'nin sistem içindeki nihai zamanlaması, diğer bloklar ve gerçek saat ağı ile yeniden doğrulanır.
