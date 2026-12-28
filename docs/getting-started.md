# Getting started

Install LinguaSRS, add a lesson and review its words.

To look around first, open the [web demo](https://lingua-srs.polv.cc/). It starts with sample lessons in Korean, Chinese and Japanese, and keeps its data in your browser ([what differs](web-demo.md)).

## Install

- **Android**: download the APK from the [latest release](https://github.com/patarapolw/lingua_srs/releases/latest) and open it. Android asks you to allow the install, and Play Protect warns that it doesn't know the app: [step by step](installing.md#on-android).
- **Windows** 10 or 11, 64-bit: download the zip from the [latest release](https://github.com/patarapolw/lingua_srs/releases/latest), extract it, and start `lingua_srs.exe`: [step by step](installing.md#on-windows).

To update later, install the new version over the old one ([Android](installing.md#updating-on-android), [Windows](installing.md#updating-on-windows)). Don't uninstall first on Android: that deletes your lessons.

## Add a lesson

1. Choose **Add Lessons** on the lessons screen.
2. Pick the **Language** you are learning, and type a **Lesson name**. `Unit 1::At school` puts the lesson *At school* in the unit *Unit 1*.
3. Type or paste the lesson, such as this one in Korean:

   ```markdown
   ---
   vocabulary:
     nouns:
       - target: 학교
         meaning: school
         examples:
           - target: 저는 **학교**에 가요.
             meaning: I go to **school**.
   ---

   Today's words are about school.
   ```

4. Check the words the app read from it, and save.

<p>
  <img src="images/phone-add-lessons.png" alt="Add Lessons on a phone: the language, the lesson name and the Markdown editor" width="31%">
</p>

You don't have to write lessons by hand:

- **Files**: import Markdown files, or a ZIP of them ([importing](features/adding-lessons.md#importing-files)).
- **Dictionaries**: *Import from* makes lessons from JMdict, the Korean Basic Dictionary or Wiktionary ([lessons from dictionaries](features/dictionaries.md)).
- **Pleco**: bring your Chinese flashcards, with or without their progress ([importing Pleco flashcards](lesson-format/pleco.md)).

[Lesson format](lesson-format.md) has every field a word can have, and [Lesson examples](lesson-format/lesson-examples.md) has whole lessons to copy.

## Review

Start a review from the queue at the top of the lessons screen, or study one lesson from the list. Think of the answer, show it, then rate how it went:

- *Again* brings the card back a few cards later, and makes it due in 1 hour.
- *Hard* makes it due in 12 hours.
- *Good* and *Easy* make it due in a day or more, longer each time.

A new card's first review has only *Again* and *Good*. [Reviewing](features/review.md) covers the daily limits, undo, cramming and the rest.

## Keep a copy

Your lessons and progress are only on your device. Save a backup now and then with *Settings → Backup and restore* ([backup](features/backup.md)).

## Get help

*Help* in the lessons screen's ⋮ menu, and *Settings → About → Documentation*, open this website
from the app. While the editor of **Add Lessons** is empty, *How to write a lesson* opens the
[lesson format](lesson-format.md).
