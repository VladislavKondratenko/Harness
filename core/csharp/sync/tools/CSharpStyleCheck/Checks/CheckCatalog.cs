using CSharpStyleCheck.Checks.Arguments;
using CSharpStyleCheck.Checks.Names;

namespace CSharpStyleCheck.Checks;

/// <summary>List of all checks of the tool; a new check is added here.</summary>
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
