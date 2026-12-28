# OpenSDR for Raspberry Pi

Облегчённый и оптимизированный под **Raspberry Pi** порт [OpenSDR](https://github.com/gojdaAE/opensdr) с поддержкой **ARMv7 NEON (`armhf`, 32-bit)** для **Raspberry Pi 2 Model B / Pi 3** и **ARM64 NEON (`arm64`, 64-bit)** для **Raspberry Pi 3 / Zero 2 W / Pi 4 / Pi 5**.

![OpenSDR Web UI](docs/screenshot.jpg)

---

## Отличия от ПК-версии (оптимизация под Raspberry Pi)

- **Низкое потребление ОЗУ:** на 32-bit `armhf` (Raspberry Pi 2B, 1 ГБ ОЗУ) буферы уменьшены в 4–8 раз (`8 МБ` IQ-кольцо, `16` каналов, `1024 px` ВФ) — сервер занимает ~50–70 МБ ОЗУ без свопа. На 64-bit `arm64` (Pi 3/4/5) — до `32` каналов и полноценный `2048 px` Retina-водопад.
- **Аппаратный SIMD NEON:** сборка с `-march=armv7-a -mfpu=neon-vfpv4` (`armhf`) и `-march=armv8-a+simd` (`arm64`) + `FFTW3f` с NEON.
- **Совместимость с современными Raspberry Pi OS:** готовые бинарники собраны под Debian Bookworm (`GLIBC <= 2.34`) — работают из коробки на **Raspberry Pi OS Bookworm (Debian 12)**, **Trixie (Debian 13)** и **Ubuntu 22.04+ ARM** (для более старых систем доступна сборка из исходников в 1 команду).
- **Zoom-DDC (`z9..z14`) + общий по-зумовый FFT (`z0..z8`)** — несколько пользователей на одном зуме не умножают нагрузку на CPU.
- **Всё из основного OpenSDR:** live-сдвиг `RF CF` из клиента, 35 Hz Spec RF/AF, HiDPI-шкала с цветной полосой бэндов, CW Decoder / Cyrillic CW Skimmer, 24/7 SNR-логгер с рассветом/закатом, 10 тем, автообновление в `/admin → Update`.

---

## Поддерживаемые модели и рекомендуемые параметры

| Модель Raspberry Pi | Архитектура ОС | Архив | Рекомендуемый SR | Пользователей |
| --- | --- | --- | --- | --- |
| **Raspberry Pi 2 Model B** | 32-bit (`armv7l` / `armhf`) | `OpenSDR-rpi-armhf.tar.gz` | `1.024 – 2.048 MSPS` | 4–8 |
| **Raspberry Pi 3 / Zero 2 W** | 32-bit `armhf` или 64-bit `arm64` | `armhf` / `arm64` | `2.048 MSPS` | 8–12 |
| **Raspberry Pi 4 B** | 64-bit (`aarch64` / `arm64`) | `OpenSDR-rpi-arm64.tar.gz` | `2.048 – 4.0 MSPS` (RX-888: `16–32 MSPS`) | 16–24 |
| **Raspberry Pi 5** | 64-bit (`aarch64` / `arm64`) | `OpenSDR-rpi-arm64.tar.gz` | `6.0 – 10.0 MSPS` (RX-888: `32–64 MSPS`) | 24–32 |

> Raspberry Pi 1 / Zero W (ARMv6 без NEON) не поддерживаются — минимальная модель **Raspberry Pi 2 Model B**.

---

## Быстрая установка одной командой (рекомендуется)

Скрипт сам определит модель Raspberry Pi и архитектуру (`armhf` или `arm64`), поставит нужные пакеты, скачает последний релиз в `/opt/opensdr`, подберёт оптимальный `opensdr.conf`, настроит `udev`-правила для USB, отключит конфликтный DVB-драйвер RTL-SDR и запустит `systemd`-сервис:

```bash
curl -sSL https://raw.githubusercontent.com/gojdaAE/opensdr-rpi/main/rpi/install.sh | bash
```

После установки открой в браузере с любого ПК в локальной сети:
- Приёмник: `http://<IP-малинки>:8073/`
- Админка: `http://<IP-малинки>:8073/admin` → вкладка **SDR**

Управление сервисом:
```bash
sudo systemctl status opensdr      # статус
sudo journalctl -u opensdr -f      # живой лог
sudo systemctl restart opensdr     # перезапуск
```

---

## Настройка драйверов приёмников на Raspberry Pi

<details open>
<summary><b>RTL-SDR (Blog V3 / V4 / R820T2)</b></summary>

Установщик `install.sh` уже ставит `librtlsdr0`, `99-opensdr.rules` и добавляет `blacklist dvb_usb_rtl28xxu`.
1. Переподключи донгл после установки (или перезагрузи малинку).
2. В `/admin → SDR` выбери `SOFT_IQ_SRC=rtlsdr`:
   - На **Pi 2 Model B** ставь `SOFT_IQ_SR=1024000` (1.024 MSPS — минимальная нагрузка на CPU) или `2048000`.
   - Для приёма КВ на **RTL-SDR Blog V3** включи `Direct Sampling = Q-branch (2)`. Для **Blog V4** оставь `0`.

</details>

<details>
<summary><b>SDRplay (RSP1 / RSP1A / RSP1B / RSP2 / RSPduo / RSPdx / MSI.SDR)</b></summary>

OpenSDR грузит `libsdrplay_api.so.3` напрямую через `dlopen()` — **никаких SoapySDR и скриптов сборки не нужно**:
1. Скачай официальный Linux-инсталлятор **SDRplay API v3** со страницы [sdrplay.com/api](https://www.sdrplay.com/api/):
   - Для 32-bit Pi OS (`armv7l`, **Pi 2 Model B**): выбирай **Raspberry Pi OS (32-bit / ARM32)**.
   - Для 64-bit Pi OS (`aarch64`, **Pi 3/4/5**): выбирай **Linux ARM64**.
2. Установи и перезапусти OpenSDR:
   ```bash
   chmod +x SDRplay_RSP_API-*.run
   sudo ./SDRplay_RSP_API-*.run
   sudo ldconfig
   sudo systemctl restart sdrplay opensdr
   ```
3. Проверь, что сервис активен: `sudo systemctl status sdrplay`.

</details>

<details>
<summary><b>RX-888 / RX-888 MkII (рекомендуется Pi 4 / Pi 5 с USB 3.0)</b></summary>

Прошивка `SDDC_FX3.img` и `99-opensdr.rules` уже идут в комплекте.
1. Подключи приёмник в **синий порт USB 3.0**.
2. Проверь обнаружение: `lsusb | grep -i 04b4`.
3. В `/admin → SDR` выбери `SOFT_IQ_SRC=rx888` и `RX888_SR=32000000` (на Pi 5 можно `64000000`).
4. Увеличь USBFS-буфер (при необходимости):
   ```bash
   echo 0 | sudo tee /sys/module/usbcore/parameters/usbfs_memory_mb
   ```

</details>

---

## Ручная установка (без скрипта)

```bash
# 1. Выбери архив под свою ОС: armhf (32-bit, Pi 2B) или arm64 (64-bit, Pi 3/4/5)
ARCH=$( [ "$(uname -m)" = "aarch64" ] && echo "arm64" || echo "armhf" )
mkdir -p ~/opensdr && cd ~/opensdr
wget "https://github.com/gojdaAE/opensdr-rpi/releases/latest/download/OpenSDR-rpi-${ARCH}.tar.gz"
tar -xzf "OpenSDR-rpi-${ARCH}.tar.gz"

# 2. Зависимости и права USB
sudo apt-get update
sudo apt-get install -y libfftw3-single3 libcurl4 libssl3 zlib1g libusb-1.0-0 librtlsdr0 libatomic1
sudo cp 99-opensdr.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules && sudo udevadm trigger

# 3. Запуск
./run_opensdr.sh
```

---

## Сборка из исходников на Raspberry Pi

```bash
sudo apt-get update
sudo apt-get install -y build-essential cmake pkg-config perl python3 \
  libfftw3-dev zlib1g-dev libfdk-aac-dev libcurl4-openssl-dev libssl-dev \
  libconfig++-dev libsqlite3-dev libusb-1.0-0 librtlsdr0
chmod +x rpi/*.sh
./rpi/build_rpi.sh
```

---

## Базовый проект и лицензия

Порт [gojdaAE/opensdr](https://github.com/gojdaAE/opensdr) на базе [RaspSDR/server](https://github.com/RaspSDR/server). См. [_LICENSE](_LICENSE) и [_COPYRIGHT](_COPYRIGHT).
