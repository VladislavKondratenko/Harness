using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace CSharpStyleCheck.Checks;

/// <summary>S16: no `var`, always an explicit type.</summary>
internal sealed class VarKeywordCheck : IStyleCheck
{
    private const string Rule = "S16";
    private const string Message = "`var` is forbidden: write the explicit type (for `new` — target-typed `new()`)";

    public IEnumerable<Finding> Check(SourceFile file)
    {
        IEnumerable<SyntaxNode> declarations = file.Root.DescendantNodes().Where(IsVarKeyword);
        foreach (SyntaxNode declaration in declarations)
        {
            yield return file.CreateFinding(declaration, Rule, Message);
        }
    }

    private static bool IsVarKeyword(SyntaxNode node)
    {
        return node is IdentifierNameSyntax { IsVar: true } or VarPatternSyntax;
    }
}
