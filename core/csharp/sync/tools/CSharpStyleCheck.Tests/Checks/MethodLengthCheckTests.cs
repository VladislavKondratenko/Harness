using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class MethodLengthCheckTests
{
    private const string Statement = "    Use();\n";

    [Theory(DisplayName = "A method longer than 30 lines (signature, braces and body) is a finding")]
    [InlineData("void Run()", 27, "")]
    [InlineData("void Run()", 28, "S11:1")]
    [InlineData("Sample()", 27, "")]
    [InlineData("Sample()", 28, "S11:1")]
    public void Check_ReportsMethodsOverThirtyLines(string signature, int bodyLines, string expected)
    {
        string members = BuildMember(signature, bodyLines);

        string result = CheckRunner.Format(new MethodLengthCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(expected, result);
    }

    [Fact(DisplayName = "Attributes above the signature are not counted; the finding is on the signature line")]
    public void Check_DoesNotCountAttributes()
    {
        string members = $"[Obsolete]\n{BuildMember("void Run()", 27)}";

        string result = CheckRunner.Format(new MethodLengthCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(string.Empty, result);
    }

    [Fact(DisplayName = "A long method with an attribute: the finding is on the signature line")]
    public void Check_ReportsLineOfSignatureAfterAttribute()
    {
        string members = $"[Obsolete]\n{BuildMember("void Run()", 28)}";

        string result = CheckRunner.Format(new MethodLengthCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal("S11:2", result);
    }

    [Fact(DisplayName = "A long local function is counted separately, the outer method is long too")]
    public void Check_ReportsLongLocalFunction()
    {
        string members = $"void Run()\n{{\n{BuildMember("void Inner()", 28)}\n}}";

        string result = CheckRunner.Format(new MethodLengthCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal("S11:1,S11:3", result);
    }

    private static string BuildMember(string signature, int bodyLines)
    {
        IEnumerable<string> statements = Enumerable.Repeat(Statement, bodyLines);
        string body = string.Join(string.Empty, statements);
        return $"{signature}\n{{\n{body}}}";
    }
}
