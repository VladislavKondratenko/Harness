using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace CSharpStyleCheck.Checks;

/// <summary>S35: LINQ пишемо ланцюжком методів, а не синтаксисом запитів.</summary>
internal sealed class QuerySyntaxCheck : IStyleCheck
{
    private const string Rule = "S35";
    private const string Message = "синтаксис запитів LINQ (`from … in`): запиши ланцюжком методів";

    public IEnumerable<Finding> Check(SourceFile file)
    {
        IEnumerable<QueryExpressionSyntax> queries = file.Root.DescendantNodes().OfType<QueryExpressionSyntax>();
        foreach (QueryExpressionSyntax query in queries)
        {
            yield return file.CreateFinding(query, Rule, Message);
        }
    }
}
