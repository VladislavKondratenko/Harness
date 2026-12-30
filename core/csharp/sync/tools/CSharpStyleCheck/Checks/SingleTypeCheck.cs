using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace CSharpStyleCheck.Checks;

/// <summary>
/// S1: один тип — один файл. Клас, запис, структура, інтерфейс, перелік чи делегат усередині іншого типу або другим
/// у файлі — порушення.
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
                string place = isNested ? "оголошено всередині іншого типу" : "— другий у файлі";
                string message = $"тип `{ReadName(type)}` {place}: винеси у власний файл";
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
