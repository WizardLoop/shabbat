# עדכון הבוט הפעיל מ־3.2.0 ל־3.2.1

[English](UPDATE_3_2_1.md) · [דף הגרסה](https://github.com/WizardLoop/shabbat/releases/tag/v3.2.1) · [גיבוי ושחזור](BACKUP_RESTORE.md)

גרסת התחזוקה מעדכנת את Composer ל־2.11.4. סכמת מסד הנתונים, חבילות ה־PHP הנעולות, הסשן של Telegram והקבוצות נשמרים. אין צורך בייבוא קבוצות או ברישום חוזר של פקודות הבוט.

## לפני שמתחילים

מריצים ב־Bash כ־root בשרת ה־Docker. הפקודות מתאימות לשירות `shabbat` בגרסה 3.2.0 שבתיקייה `/root/shabat`, בפרויקט Compose הקיים `shabbat-production-310` ועם שני כרכי האחסון הקיימים שלו. בבדיקת טסט משתמשים בתיקייה, בשם הפרויקט, בפרטי הבוט ובכרכי האחסון של הטסט. צריך מקום לתמונת Docker חדשה, לגיבוי פרטי של **שני הכרכים** ולעותק SQLite מאומת. מומלץ לבחור שעה שרחוקה מנעילה או פתיחה צפויה של קבוצה.

## הורדה, אימות ועדכון

~~~bash
(
  set -eu
  umask 077
  assets=$(mktemp -d /root/shabbat-upload-3.2.1.XXXXXX)
  cd "$assets"
  url=https://github.com/WizardLoop/shabbat/releases/download/v3.2.1
  curl --fail --location --proto '=https' "$url/shabbat-3.2.1.zip" -o shabbat-3.2.1.zip
  curl --fail --location --proto '=https' "$url/SHA256SUMS" -o SHA256SUMS
  awk '$2 == "shabbat-3.2.1.zip" && NF == 2 && length($1) == 64 && $1 !~ /[^0-9a-f]/ { print; n++ } END { if (n != 1) exit 1 }' SHA256SUMS > deployment.sha256
  sha256sum -c deployment.sha256
  unzip -p shabbat-3.2.1.zip scripts/upgrade-compose-3.2.1.sh > upgrade.sh
  bash upgrade.sh /root/shabat shabbat-production-310 "$assets"
)
~~~

בהעלאה ידנית מעתיקים את שני הקבצים מדף הגרסה לאותה תיקייה פרטית, מריצים בה את שורות האימות והחילוץ ומעבירים לסקריפט את הנתיב המלא שלה כארגומנט השלישי. הסקריפט מאמת את הגרסה הפעילה ואת הכרכים, שומר את תמונת Docker הקודמת, מעתיק את `.env` למקור החדש, מעדכן את `SOURCE_URL` ובונה את התמונה בזמן שהבוט הישן עדיין רץ. לאחר העצירה הוא מגבה את שני הכרכים יחד, בודק את התיקונים, את סביבת ההרצה ואת SQLite, שומר את תיקיית המקור הקודמת ומפעיל את הקונטיינר החדש עם אותם הכרכים. במסד עדכני של 3.2.0 רשימת המיגרציות שבוצעו תהיה ריקה. שומרים את תיקיית הגיבוי הפרטית שהסקריפט מדפיס.

## בדיקת הצלחה

אחרי המחזורים הראשונים של המתזמן מריצים בשרת את בדיקות הקריאה הבאות.

~~~bash
cd /root/shabat
docker compose -p shabbat-production-310 ps
docker compose -p shabbat-production-310 logs --tail=80 shabbat
docker compose -p shabbat-production-310 exec -T shabbat composer --no-ansi --version
docker compose -p shabbat-production-310 exec -T shabbat php bin/health.php --deep
~~~

הפלט הצפוי מציג Composer בגרסה 2.11.4, את הערך `healthy: true`, גרסת בוט `3.2.1` וקומיט שתואם לגרסה שפורסמה. מיד לאחר ההפעלה ייתכן שיופיע המצב `starting`. אפשר לבדוק גם את הפקודה `/source` בפרטי. אם הבדיקה ממשיכה להיכשל, בודקים את הלוגים לפני הפעלה מחדש.

## אם העדכון נעצר

אם הכשל אירע לפני עצירת השירות, התהליך הישן ממשיך לרוץ. אם הקונטיינר הישן רק נעצר ותיקיית המקור טרם הוחלפה, בודקים את התמונה והמצב שלו לפני שמפעילים שוב את אותו קונטיינר. אם כבר הוחלפה תיקיית המקור, עוצרים את השירות החדש ושומרים את המקור ואת מצב הנתונים הנוכחי לפני חזרה לגרסה הקודמת. בגיבוי נמצאים `source/` הישן, תג התמונה הקודמת ב־`old-image.txt`, שם התמונה המקורי של Compose ב־`compose-image.txt` וגיבוי הכרכים `state.tar.gz` עם חתימת `state.sha256`. מחזירים את המקור הקודם למיקומו המקורי, מתייגים את התמונה השמורה בשם המקורי ומפעילים עם אותו שם פרויקט ואותם כרכים באמצעות `up -d --no-build`. בודקים את [מדריך הגיבוי והשחזור](BACKUP_RESTORE.md) לפני החזרת נתונים מגיבוי. בין שתי הגרסאות אין שינוי בסכמה. שחזור עותק ישן מוחק שינויים מאוחרים במסד ואינו מבטל פעולות שכבר בוצעו בטלגרם. מקפידים על תהליך כותב אחד ואין להריץ `down -v` במהלך העדכון.
