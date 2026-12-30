using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class SingleTypeCheckTests
{
    [Theory(DisplayName = "A nested type or a second type in a file is a finding")]
    [InlineData("class A { }", "")]
    [InlineData("class A { class B { } }", "S1:1")]
    [InlineData("class A { private sealed record B(int Id); }", "S1:1")]
    [InlineData("class A { enum B { None } }", "S1:1")]
    [InlineData("class A { interface B { } struct C { } }", "S1:1,S1:1")]
    [InlineData("class A { delegate void B(); }", "S1:1")]
    [InlineData("interface A { class B { } }", "S1:1")]
    [InlineData("class A { } class B { }", "S1:1")]
    [InlineData("record A(int Id); enum B { None }", "S1:1")]
    public void Check_ReportsExtraTypes(string source, string expected)
    {
        string result = CheckRunner.Format(new SingleTypeCheck(), source);

        Assert.Equal(expected, result);
    }
}
