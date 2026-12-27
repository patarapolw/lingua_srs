# Vocabulary Section Examples

Lessons with a `## Vocabulary` section, each with the frontmatter that **Move words to frontmatter**
makes of it. The rules are in [Vocabulary sections](vocabulary-sections.md). For whole lessons with
frontmatter, see [Lesson examples](lesson-examples.md).

After each one, *The app reads* shows what comes out:

- the lesson's title and language;
- a line for each word, `[part of speech] word = meaning`, with its other fields and its examples
  under it, and the word in `**`;
- the headings of the text that the reader shows.

Without frontmatter, the app reads the same words from the section before they are moved.

## Separators

A list item is a word, a separator and a meaning. Bold and backticks around the word are dropped.
This file has no frontmatter, so it gets one, and the app guesses the language from the Hangul.

```markdown
# Separators

## Vocabulary

- 학교 — school
- 선생님 – teacher
+ 가다 - to go
1. 책 = book
* **친구**: friend
- `물`：water
```

Moved, the frontmatter is:

```yaml
target: ko
vocabulary:
  words:
    - target: 학교
      meaning: school
    - target: 선생님
      meaning: teacher
    - target: 가다
      meaning: to go
    - target: 책
      meaning: book
    - target: 친구
      meaning: friend
    - target: 물
      meaning: water
```

The app reads:

```text
title: Separators
language: ko
- [words] 학교 = school
- [words] 선생님 = teacher
- [words] 가다 = to go
- [words] 책 = book
- [words] 친구 = friend
- [words] 물 = water
lesson text: # Separators
```

## Parts of speech

A `###` heading is the part of speech of the words under it, in lowercase and joined with `_`:
`### Set phrases` is `set_phrases`. Words before any heading are `words`.

```markdown
---
vocabulary:
---

# Parts of speech

## Vocabulary

- 네 — yes

### Nouns
- 물 — water

### Set phrases
- 잘 먹겠습니다 — thanks for the meal
```

Moved, the frontmatter is:

```yaml
vocabulary:
  words:
    - target: 네
      meaning: yes
  nouns:
    - target: 물
      meaning: water
  set_phrases:
    - target: 잘 먹겠습니다
      meaning: thanks for the meal
```

The app reads:

```text
title: Parts of speech
language: ko
- [words] 네 = yes
- [nouns] 물 = water
- [set_phrases] 잘 먹겠습니다 = thanks for the meal
lesson text: # Parts of speech
```

## Chinese: pinyin and the other script

Brackets after the word give its pinyin, with tone marks or numbers, and its other form:
Traditional, in a Simplified lesson. A label such as `繁:` says which it is. Anything else, such as
`(formal)`, is a note.

```markdown
---
target: zh-CN
vocabulary:
---

# 第二课

## Vocabulary

- 学生 (xuésheng) [學生] — student
- 老师（lǎoshī）（繁：老師）（formal）：teacher
- 学习 【xue2xi2】 — to study
```

Moved, the frontmatter is:

```yaml
target: zh-CN
vocabulary:
  words:
    - target: 学生
      pinyin: xuésheng
      traditional: 學生
      meaning: student
    - target: 老师
      pinyin: lǎoshī
      traditional: 老師
      meaning: teacher
      notes: formal
    - target: 学习
      pinyin: xue2xi2
      meaning: to study
```

The app reads:

```text
title: 第二课
language: zh-CN
- [words] 学生 = student
    reading: xuésheng
    traditional: 學生
- [words] 老师 = teacher
    reading: lǎoshī
    traditional: 老師
    notes: formal
- [words] 学习 = to study
    reading: xue2xi2
lesson text: # 第二课
```

## Traditional Chinese

In a lesson with `target:` `zh-TW`, `zh-HK`, `zh-MO` or `zh-Hant`, characters in brackets are the
Simplified form.

```markdown
---
target: zh-TW
vocabulary:
---

# 第二課

## Vocabulary

- 學生 (xuéshēng) (学生) — student
```

Moved, the frontmatter is:

```yaml
target: zh-TW
vocabulary:
  words:
    - target: 學生
      pinyin: xuéshēng
      simplified: 学生
      meaning: student
```

The app reads:

```text
title: 第二課
language: zh-TW
- [words] 學生 = student
    reading: xuéshēng
    simplified: 学生
lesson text: # 第二課
```

## Korean Hanja, Japanese readings

In a Korean lesson, characters in brackets are the Hanja, also when mixed with Hangul. In a Japanese
lesson, kana in brackets is the reading.

```markdown
---
vocabulary:
---

# Hanja

## Vocabulary

- 학생 (學生) — student
- 선생님 (先生님) — teacher
```

Moved, the frontmatter is:

```yaml
vocabulary:
  words:
    - target: 학생
      hanja: 學生
      meaning: student
    - target: 선생님
      hanja: 先生님
      meaning: teacher
```

The app reads:

```text
title: Hanja
language: ko
- [words] 학생 = student
    hanja: 學生
- [words] 선생님 = teacher
    hanja: 先生님
lesson text: # Hanja
```

```markdown
---
target: ja
vocabulary:
---

# 読み

## Vocabulary

- 学生（がくせい）— student
- 先生（せんせい）— teacher
```

Moved, the frontmatter is:

```yaml
target: ja
vocabulary:
  words:
    - target: 学生
      reading: がくせい
      meaning: student
    - target: 先生
      reading: せんせい
      meaning: teacher
```

The app reads:

```text
title: 読み
language: ja
- [words] 学生 = student
    reading: がくせい
- [words] 先生 = teacher
    reading: せんせい
lesson text: # 読み
```

## Notes, examples and sentence notes

Lines indented under a word belong to it. The rules are in
[Notes and examples](vocabulary-sections.md#notes-and-examples). This word has each kind:

- a note with a label, and one without;
- an example with its translation after a separator, in brackets, and on a line of its own;
- a note under an example, which is a note on the sentence.

```markdown
---
target: zh-CN
vocabulary:
---

# 第三课

## Vocabulary

- 学生 (xuésheng) — student
  - 注：Also used for pupils.
  - 我是学生。 — I am a student.
    - Note: 是 links two nouns.
  - 他是**学生**吗？(Is he a student?)
  - 例句：我们都是学生。
    - We are all students.
    - Note: 都 comes before the verb.
  - Often seen on signs.
```

Moved, the frontmatter is:

```yaml
target: zh-CN
vocabulary:
  words:
    - target: 学生
      pinyin: xuésheng
      meaning: student
      notes:
        - Also used for pupils.
        - Often seen on signs.
      examples:
        - target: 我是**学生**。
          meaning: I am a student.
          notes: 是 links two nouns.
        - target: 他是**学生**吗？
          meaning: Is he a student?
        - target: 我们都是**学生**。
          meaning: We are all students.
          notes: 都 comes before the verb.
```

The app reads:

```text
title: 第三课
language: zh-CN
- [words] 学生 = student
    reading: xuésheng
    notes: Also used for pupils.

      Often seen on signs.
    example: 我是**学生**。 = I am a student.
      notes: 是 links two nouns.
    example: 他是**学生**吗？ = Is he a student?
    example: 我们都是**学生**。 = We are all students.
      notes: 都 comes before the verb.
lesson text: # 第三课
```

## Marking the word in an example

In an example without `**`, the app marks the word itself, also when it is conjugated: `먹다` in
`먹어요`, or `공부하다` in `공부해요`. An example with a label that doesn't have the word is kept as a note.

```markdown
---
vocabulary:
---

# Verbs

## Vocabulary

### Verbs
- 먹다 — to eat
  - 밥을 먹어요. — I eat rice.
- 공부하다 — to study
  - 매일 공부해요. — I study every day.
  - Example: 도서관에 가요. — I go to the library.
```

Moved, the frontmatter is:

```yaml
vocabulary:
  verbs:
    - target: 먹다
      meaning: to eat
      examples:
        - target: 밥을 **먹**어요.
          meaning: I eat rice.
    - target: 공부하다
      meaning: to study
      notes: "Example: 도서관에 가요. — I go to the library."
      examples:
        - target: 매일 **공부**해요.
          meaning: I study every day.
```

The app reads:

```text
title: Verbs
language: ko
- [verbs] 먹다 = to eat
    example: 밥을 **먹**어요. = I eat rice.
- [verbs] 공부하다 = to study
    notes: Example: 도서관에 가요. — I go to the library.
    example: 매일 **공부**해요. = I study every day.
lesson text: # Verbs
```

## Tables with a header row

A table is read by the [names of its columns](vocabulary-sections.md#tables). A column that the app
doesn't know becomes a note with its name. An empty cell, or `-`, is left out.

```markdown
---
target: zh-CN
vocabulary:
---

# 表格

## Vocabulary

| 汉字 | 拼音 | 繁體 | English | 词性 | 例句 | Example translation | Level |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 学生 | xuésheng | 學生 | student | nouns | 我是学生。 | I am a student. | HSK 1 |
| 学习 | xuéxí | 學習 | to study | verbs | - | | HSK 1 |
```

Moved, the frontmatter is:

```yaml
target: zh-CN
vocabulary:
  nouns:
    - target: 学生
      pinyin: xuésheng
      traditional: 學生
      meaning: student
      notes: "Level: HSK 1"
      examples:
        - target: 我是**学生**。
          meaning: I am a student.
  verbs:
    - target: 学习
      pinyin: xuéxí
      traditional: 學習
      meaning: to study
      notes: "Level: HSK 1"
```

The app reads:

```text
title: 表格
language: zh-CN
- [nouns] 学生 = student
    reading: xuésheng
    traditional: 學生
    notes: Level: HSK 1
    example: 我是**学生**。 = I am a student.
- [verbs] 学习 = to study
    reading: xuéxí
    traditional: 學習
    notes: Level: HSK 1
lesson text: # 表格
```

## A table without a header row

Without a `|---|` line under its first row, a table is read as words and their meanings.

```markdown
---
vocabulary:
---

# Table

## Vocabulary

| 학교 | school |
| **가다** | to go |
```

Moved, the frontmatter is:

```yaml
vocabulary:
  words:
    - target: 학교
      meaning: school
    - target: 가다
      meaning: to go
```

The app reads:

```text
title: Table
language: ko
- [words] 학교 = school
- [words] 가다 = to go
lesson text: # Table
```

## Text that is not about one word

An introduction, text under a `###` heading, and items that aren't words can't go into the
frontmatter. They stay in the lesson's text, under `## Vocabulary notes`, with their `###` headings.
Here, `오다` has no meaning, so it stays there too.

```markdown
---
vocabulary:
---

# Lesson 6

## Vocabulary

These words are about school.

### Verbs

Verbs end in 다.

- 가다 — to go
- 오다

## Practice

Practice text.
```

Moved, the frontmatter is:

```yaml
vocabulary:
  verbs:
    - target: 가다
      meaning: to go
```

The app reads:

```text
title: Lesson 6
language: ko
- [verbs] 가다 = to go
lesson text: # Lesson 6 · ## Vocabulary notes · ### Verbs · ## Practice
```

## Words the frontmatter already has

Words that are already in the frontmatter are skipped, ignoring case and spaces. New ones go after
the others of their part of speech. The rest of the frontmatter stays as it is, with its comments.

```markdown
---
title: Lesson 7   # comments are kept
vocabulary:
  nouns:
    - target: 학교
      meaning: school
---

# Lesson 7

## Vocabulary

### Nouns
- 학교 — school
- 교실 — classroom

### Verbs
- 배우다 — to learn
```

Moved, the frontmatter is:

```yaml
title: Lesson 7   # comments are kept
vocabulary:
  nouns:
    - target: 학교
      meaning: school
    - target: 교실
      meaning: classroom
  verbs:
    - target: 배우다
      meaning: to learn
```

The app reads:

```text
title: Lesson 7
language: ko
- [nouns] 학교 = school
- [nouns] 교실 = classroom
- [verbs] 배우다 = to learn
lesson text: # Lesson 7
```

## A Chinese lesson without frontmatter

The section has Chinese characters and no Hangul or kana, so the app guesses Chinese. When the words
are moved, it writes `target: zh`. Change it to `zh-CN` or `zh-TW` to choose the voice.

```markdown
# 第四课：家

## Vocabulary

- 妈妈 (māma) — mom
  - 我妈妈是医生。 — My mom is a doctor.
- 爸爸 (bàba) — dad
```

Moved, the frontmatter is:

```yaml
target: zh
vocabulary:
  words:
    - target: 妈妈
      pinyin: māma
      meaning: mom
      examples:
        - target: 我**妈妈**是医生。
          meaning: My mom is a doctor.
    - target: 爸爸
      pinyin: bàba
      meaning: dad
```

The app reads:

```text
title: 第四课：家
language: zh
- [words] 妈妈 = mom
    reading: māma
    example: 我**妈妈**是医生。 = My mom is a doctor.
- [words] 爸爸 = dad
    reading: bàba
lesson text: # 第四课：家
```
