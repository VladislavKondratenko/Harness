using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class QuerySyntaxCheckTests
{
    [Theory(DisplayName = "Синтаксис запитів LINQ — знахідка, ланцюжок методів — ні")]
    [InlineData("int[] Find(int[] rows) => (from row in rows where row > 1 select row).ToArray();", "S35:1")]
    [InlineData("int[] Find(int[] rows) => rows.Where(row => row > 1).ToArray();", "")]
    public void Check_ReportsQuerySyntax(string members, string expected)
    {
        string result = CheckRunner.Format(new QuerySyntaxCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(expected, result);
    }
}
