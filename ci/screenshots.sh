#!/bin/bash
# Снимки экрана приложения в симуляторе с демонстрационными книгами.
set -euo pipefail
OUT="$PWD/shots"; mkdir -p "$OUT"
APP=dd/Build/Products/Debug-iphonesimulator/Audiobooks.app
[ -d "$APP" ] || APP=$(ls -d dd/Build/Products/Debug-iphonesimulator/*.app | head -1)
BUNDLE=com.arthuralend.audiobooks

# Тихая дорожка на 25 минут
python3 - <<'PY'
import wave
with wave.open('demo.wav', 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000); w.writeframes(b'\0\0' * 16000 * 60 * 25)
PY
afconvert -f m4af -d aac -b 16000 demo.wav demo.m4a

demo() { # папка_документов
  while IFS='|' read -r author title parts; do
    mkdir -p "$1/$author/$title"
    for n in $(seq 1 "$parts"); do cp demo.m4a "$1/$author/$title/$(printf '%02d' "$n") Глава $n.m4a"; done
  done <<'LIST'
Вера Лесная|Атлас тишины|6
Михаил Северин|Береговые письма|5
Анна Ветрова|Город и ветер|8
Павел Рощин|Линия сада|4
Михаил Булгаков|Мастер и Маргарита|12
Фёдор Достоевский|Преступление и наказание|14
Жюль Верн|Двадцать тысяч лье под водой|10
Билл Брайсон|Краткая история почти всего на свете|9
LIST
}

shoot() { # тип_устройства имя
  local id; id=$(xcrun simctl create "$2" "$1")
  xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b >/dev/null
  xcrun simctl status_bar "$id" override --time 9:41 --batteryLevel 100 --batteryState charged || true
  xcrun simctl install "$id" "$APP"
  xcrun simctl launch "$id" $BUNDLE -AppleLanguages '(ru)' >/dev/null; sleep 12
  xcrun simctl io "$id" screenshot "$OUT/$2-empty.png"
  xcrun simctl terminate "$id" $BUNDLE
  demo "$(xcrun simctl get_app_container "$id" $BUNDLE data)/Documents"
  xcrun simctl launch "$id" $BUNDLE -AppleLanguages '(ru)' >/dev/null; sleep 20
  xcrun simctl io "$id" screenshot "$OUT/$2-first.png"
  xcrun simctl terminate "$id" $BUNDLE
  local book="Вера Лесная/Атлас тишины"
  xcrun simctl launch "$id" $BUNDLE -AppleLanguages '(ru)' -lastBookID "\"$book\"" >/dev/null; sleep 12
  xcrun simctl io "$id" screenshot "$OUT/$2-player.png"
  xcrun simctl terminate "$id" $BUNDLE
  xcrun simctl launch "$id" $BUNDLE -AppleLanguages '(ru)' -lastBookID "\"$book\"" -demoLibraryOpen YES >/dev/null; sleep 12
  xcrun simctl io "$id" screenshot "$OUT/$2-library.png"
  xcrun simctl terminate "$id" $BUNDLE
  xcrun simctl launch "$id" $BUNDLE -AppleLanguages '(ru)' -lastBookID "\"$book\"" -demoLibraryOpen YES -appearance dark >/dev/null; sleep 12
  xcrun simctl io "$id" screenshot "$OUT/$2-dark.png"
  xcrun simctl shutdown "$id"
}

xcrun simctl list devicetypes | grep -E "iPhone|iPad" | tail -25
PHONE=$(xcrun simctl list devicetypes | grep -oE "com.apple.CoreSimulator.SimDeviceType.iPhone-1[67]-Pro$|com.apple.CoreSimulator.SimDeviceType.iPhone-1[67]-Pro\)" | tr -d ')' | tail -1)
SE=$(xcrun simctl list devicetypes | grep -oE "com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation" | tail -1)
PAD=$(xcrun simctl list devicetypes | grep -oE "com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11[A-Za-z0-9-]*" | tail -1)
shoot "$PHONE" iphone
[ -n "$SE" ] && shoot "$SE" se || true
shoot "$PAD" ipad
