using CSharpStyleCheck.Checks.Functions;
using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace CSharpStyleCheck.Checks;

/// <summary>
/// S13: at most 3 parameters per method; constructors, implementations of framework interfaces (`ILogger.Log`) and
/// overrides (`override`) of base class methods do not count: the framework sets the signature.
/// </summary>
internal sealed class ParameterCountCheck : IStyleCheck
{
    private const string Rule = "S13";
    private const int MaxParameters = 3;

    public IEnumerable<Finding> Check(SourceFile file)
    {
        IEnumerable<FunctionInfo> functions = FunctionFinder.Find(file.Root, FunctionKind.Method, FunctionKind.LocalFunction);
        foreach (FunctionInfo function in functions)
        {
            int count = function.Parameters?.Parameters.Count ?? 0;
            bool isFrameworkSignature = FrameworkContractMethods.IsImplementation(function.Node) || IsOverride(function.Node);
            if (count > MaxParameters && isFrameworkSignature is false)
            {
                string message = $"method `{function.Name}` has {count} parameters, limit is {MaxParameters}";
                yield return file.CreateFinding(function.Anchor, Rule, message);
            }
        }
    }

    private static bool IsOverride(SyntaxNode node) =>
        node is MethodDeclarationSyntax method && method.Modifiers.Any(SyntaxKind.OverrideKeyword);
}
