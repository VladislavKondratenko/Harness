namespace CSharpStyleCheck.Checks.Names;

/// <summary>
/// Слова одного проєкту понад загальні (C1): дієслова предмета (`ship`) і методи контрактів обробників
/// (`IToolHandler.HandleAsync`), назву яких задає інтерфейс, а не автор реалізації.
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
