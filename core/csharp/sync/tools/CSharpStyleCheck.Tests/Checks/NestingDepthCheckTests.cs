using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class NestingDepthCheckTests
{
    [Theory(DisplayName = "A third level of nested control blocks is a finding on that block's line")]
    [InlineData("if (a) { foreach (int item in items) { Use(item); } }", "")]
    [InlineData("if (a) { if (b) { if (c) { Use(); } } }", "S12:1")]
    [InlineData("if (a) { if (b) { if (c) { if (d) { Use(); } } } }", "S12:1")]
    [InlineData("try { if (a) { while (b) { Use(); } } } catch { }", "S12:1")]
    [InlineData("try { Use(); } catch { if (a) { foreach (int item in items) { Use(); } } }", "S12:1")]
    [InlineData("using (Stream stream = Open()) { if (a) { if (b) { Use(); } } }", "S12:1")]
    [InlineData("using Stream stream = Open(); if (a) { if (b) { Use(); } }", "")]
    [InlineData("if (a) { if (b) { int value = state switch { 1 => 2, _ => 3 }; } }", "")]
    public void Check_ReportsDepthOverTwo(string body, string expected)
    {
        string result = CheckRunner.Format(new NestingDepthCheck(), SampleSource.BuildMethodSource(body));

        Assert.Equal(expected, result);
    }

    [Fact(DisplayName = "The finding is on the third block, not at the start of the method")]
    public void Check_ReportsLineOfDeepStatement()
    {
        string body = """
            if (a)
            {
                foreach (int item in items)
                {
                    while (b)
                    {
                        Use(item);
                    }
                }
            }
            """;

        string result = CheckRunner.Format(new NestingDepthCheck(), SampleSource.BuildMethodSource(body));

        Assert.Equal("S12:5", result);
    }

    [Fact(DisplayName = "An else if chain does not increase nesting")]
    public void Check_DoesNotDeepenElseIfChain()
    {
        string body = """
            if (a)
            {
                Use(1);
            }
            else if (b)
            {
                foreach (int item in items)
                {
                    Use(item);
                }
            }
            else
            {
                Use(3);
            }
            """;

        string result = CheckRunner.Format(new NestingDepthCheck(), SampleSource.BuildMethodSource(body));

        Assert.Equal(string.Empty, result);
    }

    [Fact(DisplayName = "A lambda body counts as a separate unit from zero")]
    public void Check_CountsLambdaBodyIndependently()
    {
        string body = """
            if (a)
            {
                foreach (int item in items)
                {
                    items.ForEach(value =>
                    {
                        if (b)
                        {
                            Use(value);
                        }
                    });
                }
            }
            """;

        string result = CheckRunner.Format(new NestingDepthCheck(), SampleSource.BuildMethodSource(body));

        Assert.Equal(string.Empty, result);
    }

    [Fact(DisplayName = "A local function counts as a separate unit from zero")]
    public void Check_CountsLocalFunctionIndependently()
    {
        string body = """
            if (a)
            {
                foreach (int item in items)
                {
                    void Inner()
                    {
                        if (b)
                        {
                            Use();
                        }
                    }
                }
            }
            """;

        string result = CheckRunner.Format(new NestingDepthCheck(), SampleSource.BuildMethodSource(body));

        Assert.Equal(string.Empty, result);
    }
}
