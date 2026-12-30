namespace CSharpStyleCheck.Checks.Names;

/// <summary>
/// Verbs a method name may start with (C1); the vague `Process` and `Handle` are deliberately absent.
/// Verbs of one project's domain are not added here: they belong in `tools/style-verbs.local.txt` (`LocalVocabulary`).
/// </summary>
internal static class AllowedVerbs
{
    // The first five lines are the basic verb set, then those typical for C# and applications.
    // `Calculate` is deliberately absent: for computing there is one word — `Compute` (C1: one concept — one word).
    private const string VerbText = """
        add append apply assert build can check collect compare compute configure contains convert count create decode
        describe detect draw drop encode ensure estimate evaluate expand extract fill filter find fit flatten format from
        get group has is iterate join list load locate main make match measure merge normalize parse plot prepare
        print rank read remove render report require reset resolve run save scan score search select set should skip sort
        split strip summarize test to transform update validate walk write
        try map register invoke execute dispose equals generate schedule start stop open close begin end commit rollback
        flush clear insert delete enqueue dequeue push pop peek advance sample shuffle pick next round clamp export import seed
        plan choose dispatch acquire release place publish assign combine copy accept complete record hash with
        resume return replace relocate
        verify grant raise drive finish warn fail
        trim clean assess mark
        truncate reverse mutate poison toggle
        activate unload
        reject align restore archive reorder
        serialize deserialize
        watch cancel wait track submit launch request react classify bind expect
        reopen fetch upload download
        send resend confirm issue consume
        erase listen
        sign rotate refresh exchange withdraw take expire
        invite authenticate authorize connect change shift restart
        undo rename decide
        adjust correct move pause revert arrange inspect compose attach include replay
        encrypt decrypt
        """;

    private static readonly char[] WordSeparators = [' ', '\n', '\r'];

    private static readonly HashSet<string> Words = ParseWords();

    public static bool Contains(string word)
    {
        return Words.Contains(word);
    }

    private static HashSet<string> ParseWords()
    {
        string[] words = VerbText.Split(WordSeparators, StringSplitOptions.RemoveEmptyEntries);
        return new(words, StringComparer.OrdinalIgnoreCase);
    }
}
