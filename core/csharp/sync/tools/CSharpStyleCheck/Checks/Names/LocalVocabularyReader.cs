using System.Text.RegularExpressions;

namespace CSharpStyleCheck.Checks.Names;

/// <summary>
/// Reads the optional `tools/style-verbs.local.txt`: words separated by spaces or new lines, `#` starts a comment.
/// </summary>
internal static partial class LocalVocabularyReader
{
    public const string RelativePath = "tools/style-verbs.local.txt";

    private const char CommentMark = '#';

    private static readonly char[] WordSeparators = [' ', '\t'];

    public static LocalVocabulary Read(string baseDirectory)
    {
        string path = Path.Combine(baseDirectory, RelativePath);
        return File.Exists(path) ? Parse(File.ReadAllLines(path)) : LocalVocabulary.Empty;
    }

    private static LocalVocabulary Parse(IReadOnlyList<string> lines)
    {
        List<string> words = [.. lines.SelectMany(SplitLine)];
        List<string> verbs = [.. words.Where(word => CreateVerbPattern().IsMatch(word))];
        List<string> handlerMethods = [.. words.Where(word => CreateHandlerMethodPattern().IsMatch(word))];
        string? unknown = words.Except(verbs).Except(handlerMethods).FirstOrDefault();
        string? error = unknown is null ? null : $"{RelativePath}: `{unknown}` — neither a verb nor `IName.Method`";
        return new() { Verbs = verbs, HandlerMethods = handlerMethods, Error = error };
    }

    private static string[] SplitLine(string line)
    {
        string content = line.Split(CommentMark)[0];
        return content.Split(WordSeparators, StringSplitOptions.RemoveEmptyEntries);
    }

    [GeneratedRegex("^[A-Za-z]+$")]
    private static partial Regex CreateVerbPattern();

    [GeneratedRegex(@"^I[A-Z]\w*\.[A-Z]\w*$")]
    private static partial Regex CreateHandlerMethodPattern();
}
