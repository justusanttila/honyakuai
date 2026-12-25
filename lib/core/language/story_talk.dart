/// How a chat speaks of what happens in a book, for the prompts of every
/// chat about one. Novels often tell the story as "I", and a model answering
/// about such a passage turns that into "you", as if the reader were the
/// protagonist.
const readerOutsideStoryRule =
    'The person you talk with is reading the story and is not in it, also '
    'when it is told in the first person or they ask with "I" or "you" about '
    'a character. In your own words, "you" is only ever that person. Call '
    'the characters by name; the "I" of the text is whoever narrates there: '
    'use their name, or "the narrator" when you don\'t know it, and never '
    'guess a name. Lines you quote or translate keep their own "I" and "you".';
