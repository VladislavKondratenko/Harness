using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace CSharpStyleCheck.Checks.Arguments;

/// <summary>S22: no more than one action in a call argument or string interpolation.</summary>
internal sealed class ArgumentActionCheck : IStyleCheck
{
    private const string Rule = "S22";
    private const string Unnamed = "(unnamed)";
    private const string ImplicitCreationName = "new()";
    private const string InterpolationMessage = "more than one action in an interpolation: move the value to a variable named by meaning";

    public IEnumerable<Finding> Check(SourceFile file)
    {
        bool skipsLambdaBodies = LambdaBodyExemptFiles.IsExempt(file.DisplayPath);
        foreach (SyntaxNode node in file.Root.DescendantNodes())
        {
            if (skipsLambdaBodies && IsInsideLambdaBody(node))
            {
                continue;
            }

            string? message = FindMessage(node);
            if (message is not null)
            {
                yield return file.CreateFinding(node, Rule, message);
            }
        }
    }

    private static bool IsInsideLambdaBody(SyntaxNode node)
    {
        return node.Ancestors().Any(ancestor => ancestor is LambdaExpressionSyntax or AnonymousMethodExpressionSyntax);
    }

    private static string? FindMessage(SyntaxNode node)
    {
        if (node is ArgumentSyntax { Parent: ArgumentListSyntax list } argument)
        {
            bool isAcceptable = ExpressionShape.IsAcceptableArgument(argument.Expression);
            return isAcceptable ? null : $"more than one action in an argument of `{FormatCallName(list)}`: move to a variable named by meaning";
        }

        if (node is InterpolationSyntax interpolation)
        {
            bool isAcceptable = ExpressionShape.IsAcceptable(interpolation.Expression);
            return isAcceptable ? null : InterpolationMessage;
        }

        return null;
    }

    private static string FormatCallName(ArgumentListSyntax list)
    {
        return list.Parent switch
        {
            InvocationExpressionSyntax invocation => FormatCalleeName(invocation.Expression),
            ObjectCreationExpressionSyntax creation => creation.Type.ToString(),
            ImplicitObjectCreationExpressionSyntax => ImplicitCreationName,
            _ => Unnamed,
        };
    }

    private static string FormatCalleeName(ExpressionSyntax callee)
    {
        return callee switch
        {
            MemberAccessExpressionSyntax access => access.Name.Identifier.Text,
            SimpleNameSyntax simple => simple.Identifier.Text,
            _ => Unnamed,
        };
    }
}
