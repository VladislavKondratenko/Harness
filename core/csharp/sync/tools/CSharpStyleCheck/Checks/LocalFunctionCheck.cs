using CSharpStyleCheck.Checks.Functions;
using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;

namespace CSharpStyleCheck.Checks;

/// <summary>S32: метод не оголошується всередині іншого методу; виносимо в приватний метод класу.</summary>
internal sealed class LocalFunctionCheck : IStyleCheck
{
    private const string Rule = "S32";

    public IEnumerable<Finding> Check(SourceFile file)
    {
        IEnumerable<FunctionInfo> functions = FunctionFinder.Find(file.Root, FunctionKind.LocalFunction);
        foreach (FunctionInfo function in functions)
        {
            string message = $"метод `{function.Name}` оголошено всередині іншого методу: винеси в приватний метод класу";
            yield return file.CreateFinding(function.Anchor, Rule, message);
        }
    }
}
