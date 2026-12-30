namespace CSharpStyleCheck.Checks.Names;

/// <summary>
/// Words of one project beyond the common ones (C1): domain verbs (`ship`) and handler contract methods
/// (`IToolHandler.HandleAsync`), whose name is set by the interface, not by the implementer.
/// </summary>
internal sealed record class LocalVocabulary
{
    public static readonly LocalVocabulary Empty = new() { Verbs = [], HandlerMethods = [] };

    public required IReadOnlyList<string> Verbs { get; init; }
    public required IReadOnlyList<string> HandlerMethods { get; init; }
    public string? Error { get; init; }

    public bool ContainsVerb(string word)
    {
        return Verbs.Contains(word, StringComparer.OrdinalIgnoreCase);
    }

    public bool ContainsHandlerMethod(string interfaceName, string methodName)
    {
        string entry = $"{interfaceName}.{methodName}";
        return HandlerMethods.Contains(entry, StringComparer.Ordinal);
    }
}
