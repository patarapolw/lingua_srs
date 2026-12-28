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

/// A Japanese lesson whose recordings and images have http:// links, on an
/// address kept for examples (#643): Markdown's, and raw HTML's.
export const httpMediaLesson = {
  name: 'web-check-http-media.md',
  text:
    '---\ntarget: ja\nmeaning: en\nvocabulary:\n  verbs:\n' +
    '    - target: 食べる\n      reading: たべる\n      meaning: to eat\n' +
    '      audio: http://192.0.2.1/word.mp3\n' +
    '      examples:\n        - target: パンを**食べる**。\n          meaning: I eat bread.\n' +
    '          audio: http://192.0.2.1/sentence.mp3\n' +
    '---\n\n# Web check http media\n\n食べる <AudioButton src="http://192.0.2.1/reader.mp3">\n\n' +
    '![Markdown image](http://192.0.2.1/markdown.png)\n\n' +
    '<img alt="HTML image" src="http://192.0.2.1/html.png">\n',
};
