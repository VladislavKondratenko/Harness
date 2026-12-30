using CSharpStyleCheck.Checks.Functions;
using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;

namespace CSharpStyleCheck.Checks;

/// <summary>S32: a method is not declared inside another method; move it to a private class method.</summary>
internal sealed class LocalFunctionCheck : IStyleCheck
{
    private const string Rule = "S32";

    public IEnumerable<Finding> Check(SourceFile file)
    {
        IEnumerable<FunctionInfo> functions = FunctionFinder.Find(file.Root, FunctionKind.LocalFunction);
        foreach (FunctionInfo function in functions)
        {
            string message = $"method `{function.Name}` is declared inside another method: move it to a private class method";
            yield return file.CreateFinding(function.Anchor, Rule, message);
        }
    }
}
