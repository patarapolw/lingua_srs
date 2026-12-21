// Sample lessons that checks of more than one screen import.

/// A Japanese lesson with reading cards turned on by its `cards:` (#470).
export const readingLesson = {
  name: 'web-check-reading.md',
  text:
    '---\ntarget: ja\nmeaning: en\ncards: [reading, meaning-reading]\nvocabulary:\n' +
    '  kanji:\n    - target: 飲\n      onyomi: イン / オン\n      kunyomi: の.む\n' +
    '      meaning: drink\n  verbs:\n' +
    '    - target: 食べる\n      reading: たべる\n      meaning: to eat\n' +
    '      examples:\n        - target: パンを**食べる**。\n          meaning: I eat bread.\n' +
    '---\n\n# Web check reading\n',
};
