using CSharpStyleCheck.Checks.Arguments;
using CSharpStyleCheck.Checks.Names;

namespace CSharpStyleCheck.Checks;

/// <summary>Перелік усіх перевірок інструмента; нова перевірка додається тут.</summary>
internal static class CheckCatalog
{
    public static IReadOnlyList<IStyleCheck> ListAll(LocalVocabulary vocabulary)
    {
        return
        [
            new ShortNameCheck(),
            new MethodVerbCheck(vocabulary),
            new ArgumentActionCheck(),
            new LogicalSectionCheck(),
            new LocalFunctionCheck(),
            new QuerySyntaxCheck(),
            new SingleTypeCheck(),
            new MethodLengthCheck(),
            new NestingDepthCheck(),
            new ParameterCountCheck(),
            new VarKeywordCheck(),
        ];
    }
}
