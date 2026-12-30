using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class LogicalSectionCheckTests
{
    [Fact(DisplayName = "Eight statements without a single blank line — a finding on the method name")]
    public void Check_ReportsSolidBody()
    {
        string members = """
            void Run()
            {
                int a = 1;
                int b = 2;
                int c = 3;
                int d = 4;
                int e = 5;
                int f = 6;
                int g = 7;
                int h = 8;
            }
            """;

        string result = CheckRunner.Format(new LogicalSectionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal("S26:1", result);
    }

    [Fact(DisplayName = "Seven statements without breaks — not yet a violation")]
    public void Check_AllowsSevenStatements()
    {
        string members = """
            void Run()
            {
                int a = 1;
                int b = 2;
                int c = 3;
                int d = 4;
                int e = 5;
                int f = 6;
                int g = 7;
            }
            """;

        string result = CheckRunner.Format(new LogicalSectionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(string.Empty, result);
    }

    [Fact(DisplayName = "Eight statements with one break between sections — normal")]
    public void Check_AllowsEightStatementsWithOneGap()
    {
        string members = """
            void Run()
            {
                int a = 1;
                int b = 2;
                int c = 3;
                int d = 4;

                int e = 5;
                int f = 6;
                int g = 7;
                int h = 8;
            }
            """;

        string result = CheckRunner.Format(new LogicalSectionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(string.Empty, result);
    }

    [Fact(DisplayName = "Uniform expression statements (registrations) — one block, not a violation")]
    public void Check_AllowsHomogeneousExpressionStatements()
    {
        string members = """
            void Run()
            {
                Use(1);
                Use(2);
                Use(3);
                Use(4);
                Use(5);
                Use(6);
                Use(7);
                Use(8);
                Use(9);
            }
            """;

        string result = CheckRunner.Format(new LogicalSectionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(string.Empty, result);
    }

    [Fact(DisplayName = "A blank line after each of six statements — a finding")]
    public void Check_ReportsScatteredBody()
    {
        string members = """
            void Run()
            {
                int a = 1;

                int b = 2;

                int c = 3;

                int d = 4;

                int e = 5;

                int f = 6;
            }
            """;

        string result = CheckRunner.Format(new LogicalSectionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal("S26:1", result);
    }

    [Fact(DisplayName = "Five statements with breaks between all — not yet a violation")]
    public void Check_AllowsFiveScatteredStatements()
    {
        string members = """
            void Run()
            {
                int a = 1;

                int b = 2;

                int c = 3;

                int d = 4;

                int e = 5;
            }
            """;

        string result = CheckRunner.Format(new LogicalSectionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(string.Empty, result);
    }

    [Fact(DisplayName = "Four statements with one break missing — normal")]
    public void Check_AllowsMixedGaps()
    {
        string members = """
            void Run()
            {
                int a = 1;

                int b = 2;
                int c = 3;

                int d = 4;
            }
            """;

        string result = CheckRunner.Format(new LogicalSectionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(string.Empty, result);
    }

    [Fact(DisplayName = "A line with a comment does not count as blank")]
    public void Check_DoesNotTreatCommentAsGap()
    {
        string members = """
            void Run()
            {
                int a = 1;
                // why exactly so
                int b = 2;
                int c = 3;
                int d = 4;
                int e = 5;
                int f = 6;
                int g = 7;
                int h = 8;
            }
            """;

        string result = CheckRunner.Format(new LogicalSectionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal("S26:1", result);
    }
}
