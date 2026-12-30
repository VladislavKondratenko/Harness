using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace CSharpStyleCheck.Checks;

/// <summary>
/// S1: one type — one file. A class, record, struct, interface, enum or delegate inside another type, or second
/// in a file, is a violation.
/// </summary>
internal sealed class SingleTypeCheck : IStyleCheck
{
    private const string Rule = "S1";

    public IEnumerable<Finding> Check(SourceFile file)
    {
        IEnumerable<MemberDeclarationSyntax> types = file.Root.DescendantNodes().OfType<MemberDeclarationSyntax>().Where(IsType);
        bool hasOuterType = false;
        foreach (MemberDeclarationSyntax type in types)
        {
            bool isNested = type.Parent is TypeDeclarationSyntax;
            if (isNested || hasOuterType)
            {
                string place = isNested ? "is declared inside another type" : "is the second one in the file";
                string message = $"type `{ReadName(type)}` {place}: move it to its own file";
                yield return file.CreateFinding(type, Rule, message);
            }

            hasOuterType |= isNested is false;
        }
    }

    private static bool IsType(MemberDeclarationSyntax member)
    {
        return member is BaseTypeDeclarationSyntax or DelegateDeclarationSyntax;
    }

    private static string ReadName(MemberDeclarationSyntax type)
    {
        return type switch
        {
            BaseTypeDeclarationSyntax declared => declared.Identifier.Text,
            DelegateDeclarationSyntax declared => declared.Identifier.Text,
            _ => string.Empty,
        };
    }
}
