# Что нового в PetDesk · What's new in PetDesk

Раздел каждой версии становится текстом релиза на GitHub и окна обновления в приложении: сначала по-русски, затем по-английски.

Each version's section becomes the GitHub release text and the update window in the app: Russian first, then English.

## 1.3.1 — 2026-12-16

- Исправлено мигание питомца после того, как ноутбук закрыли и открыли: цвета больше не скачут между двумя оттенками.

**English**

- Fixed the pet flickering after the laptop was closed and opened: its colors no longer jump between two shades.

## 1.3.0 — 2026-12-15

- Новый питомец — хомячок Орешек: золотистый, с пухлыми защёчными мешками, которые раздуваются от радости, и двумя передними зубками.
- У питомцев новые лапки: короткие и мягкие, растут из боков и не выглядят приклеенными, а ладошки чуть светлее шерсти.
- Спрятанный питомец снова появляется на текущем рабочем столе, даже поверх приложения на весь экран.
- В своих питомцах можно задать защёчные мешки (`pouches`) и передние зубки (`teeth`).

**English**

- A new pet: Oreshek the hamster, golden, with chubby cheek pouches that puff up when happy and two front teeth.
- The pets have new arms: short and soft, growing from the sides instead of looking stuck on, with paws a little lighter than the fur.
- A hidden pet shows up again on the current Space, even over a full-screen app.
- Your own pets can have cheek pouches (`pouches`) and front teeth (`teeth`).

## 1.2.0 — 2026-12-14

- Котик Уголёк стал милее: белые мордочка, грудка и лапки, нос-сердечко, ошейник с колокольчиком, глаза побольше и мягкие уши.
- У Уголька появились кошачьи повадки: в паузах месит клавиатуру, мурчит, когда его гладят, и медленно моргает курсору рядом.
- Питомец держит файлы с полки в лапке и протягивает их, когда подносишь курсор.
- Остальные питомцы тоже стали милее: у всех, кроме Кваки, глаза побольше; у Пончика бабочка и светлые лапки, у Зефира бантик и нос-сердечко, у Мочи голубой ошейник, у Гоши бабочка на шее, у Рыжика, Мочи и Тоши мягкие уши.
- Все питомцы наклоняют голову на новости, а когда курсор рядом, их глаза становятся больше и блестят.
- В своих питомцах можно задать `socks`, `eyeSize`, `softEars`, `collar`, `bowTie`, `hairBow`, `catHabits` и нос `heart`.

**English**

- Ugolek the cat is cuter: a white muzzle, chest and paws, a heart nose, a collar with a bell, bigger eyes and soft ears.
- Ugolek has cat habits: kneads the keyboard in pauses, purrs when petted and slow-blinks at a nearby cursor.
- The pet holds files from the shelf in its paw and holds them out when the cursor comes near.
- The other pets are cuter too: bigger eyes for all but Kvaka; Ponchik has a bow tie and light paws, Zefir a hair bow and a heart nose, Mochi a blue collar, Gosha a bow tie on the neck, and Ryzhik, Mochi and Tosha soft ears.
- Every pet tilts its head at news, and its eyes grow bigger and sparkle when the cursor is near.
- Your own pets can have `socks`, `eyeSize`, `softEars`, `collar`, `bowTie`, `hairBow`, `catHabits` and a `heart` nose.

## 1.1.5 — 2026-12-13

- Новый питомец — енотик Тоша: серый, с тёмной маской вокруг глаз и полосатым хвостом.
- В своих питомцах можно задать маску вокруг глаз (`mask`) и кольца на пушистом хвосте (`tailRings`).

**English**

- A new pet: Tosha the raccoon, grey, with a dark mask around the eyes and a striped tail.
- Your own pets can have a mask around the eyes (`mask`) and rings on a bushy tail (`tailRings`).

## 1.1.4 — 2026-12-13

- В окне установщика появилась подсказка: как перетащить PetDesk в «Программы» и открыть его в первый раз, если macOS предупреждает о неизвестном разработчике.
- PetDesk можно установить одной командой в Терминале, без предупреждения macOS: `curl -fsSL https://raw.githubusercontent.com/webdozerz/PetDesk/main/install.sh | bash`.

**English**

- The installer window now shows how to drag PetDesk to Applications and open it the first time, when macOS warns about an unidentified developer.
- PetDesk installs with one Terminal command, without the macOS warning: `curl -fsSL https://raw.githubusercontent.com/webdozerz/PetDesk/main/install.sh | bash`.

## 1.1.3 — 2026-12-13

- Если разрешить «Мониторинг ввода», когда PetDesk уже запущен, он сам перезапускается и сразу начинает реагировать на печать. Раньше питомец ждал, пока его перезапустят вручную.

**English**

- When you allow Input Monitoring while PetDesk is running, it restarts by itself and reacts to typing right away. Before, the pet waited for you to restart it.

## 1.1.2 — 2026-12-13

- У PetDesk появилась иконка.
- Релизы теперь подписаны одним сертификатом, и разрешение «Мониторинг ввода» сохраняется при обновлениях. После перехода с 1.1.1 и более ранних версий macOS забудет его в последний раз: питомец заметит это и подскажет, как вернуть реакцию на клавиатуру.

**English**

- PetDesk has an app icon.
- Releases are now signed with one certificate, so the Input Monitoring permission survives updates. Updating from 1.1.1 or earlier makes macOS forget it one last time: the pet notices and shows how to bring keyboard reactions back.

## 1.1.1 — 2026-12-13

- Если вы закрыли PetDesk кнопкой «Выйти», он больше не запускается сам от сигналов ИИ-агентов и терминала. Питомец вернётся, когда вы откроете его снова или вызовете командой: «Сказать питомцу», «Позвать питомца» и другими.

**English**

- After you quit PetDesk, signals from AI agents and the terminal no longer launch it. The pet comes back when you open it or call it with a command: Tell the Pet, Call the Pet and others.

## 1.1.0 — 2026-12-13

- PetDesk обновляется сам: в меню появился пункт «Проверить обновления…», а раз в день приложение проверяет новые версии само, если вы это разрешили. Эту версию нужно установить вручную, следующие придут через приложение.

**English**

- PetDesk updates itself: the menu has "Check for Updates…", and once a day the app looks for new versions if you allow it. Install this version by hand; the next ones come through the app.

## 1.0.0 — 2026-12-12

- Первый выпуск.

**English**

- First release.
