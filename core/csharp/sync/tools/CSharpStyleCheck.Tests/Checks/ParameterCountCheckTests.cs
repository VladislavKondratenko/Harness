using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class ParameterCountCheckTests
{
    [Theory(DisplayName = "More than 3 parameters in a method is a finding; constructors do not count")]
    [InlineData("void Run(int a, int b, int c) { }", "")]
    [InlineData("void Run(int a, int b, int c, CancellationToken token) { }", "S13:1")]
    [InlineData("Sample(int a, int b, int c, int d, int e) { }", "")]
    [InlineData("void Run() { void Inner(int a, int b, int c, int d) { } }", "S13:1")]
    [InlineData("void Run(int a, int b, int c, int d);", "S13:1")]
    public void Check_ReportsMoreThanThreeParameters(string members, string expected)
    {
        string result = CheckRunner.Format(new ParameterCountCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(expected, result);
    }

    [Fact(DisplayName = "[DllImport] declarations count as ordinary methods: the native ABI exception is gone (stage 8.5)")]
    public void Check_ReportsForeignAbiDeclarations()
    {
        const string members = "[DllImport(\"lib\")] static extern bool Calc(int a, int b, int c, int d);";
        const string expected = "S13:1";

        string result = CheckRunner.Format(new ParameterCountCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(expected, result);
    }

    [Theory(DisplayName = "A framework method with over 3 parameters is not caught, another method of the type is")]
    [InlineData("class Logger : ILogger { public void Log<T>(int a, int b, T c, Exception? d, Func<T, string> e) { } }", "")]
    [InlineData("class Logger : ILogger { void ILogger.Log<T>(int a, int b, T c, Exception? d, Func<T, string> e) { } }", "")]
    [InlineData("class Logger : ILogger { public void Write(int a, int b, int c, int d) { } }", "S13:1")]
    [InlineData("class Denied : IAuthorizationMiddlewareResultHandler { public Task HandleAsync(int a, int b, int c, int d) { } }", "")]
    [InlineData("class Logger { public void Log(int a, int b, int c, int d) { } }", "S13:1")]
    public void Check_SkipsFrameworkContracts(string source, string expected)
    {
        string result = CheckRunner.Format(new ParameterCountCheck(), source);

        Assert.Equal(expected, result);
    }

    [Theory(DisplayName = "An override of a base class method with more than 3 parameters is not caught, an ordinary method is")]
    [InlineData("class Invoker : CallInvoker { public override void Call(int a, int b, int c, int d) { } }", "")]
    [InlineData("class Invoker : CallInvoker { public void Call(int a, int b, int c, int d) { } }", "S13:1")]
    [InlineData("class Invoker : CallInvoker { public new void Call(int a, int b, int c, int d) { } }", "S13:1")]
    public void Check_SkipsOverrides(string source, string expected)
    {
        string result = CheckRunner.Format(new ParameterCountCheck(), source);

        Assert.Equal(expected, result);
    }

    [Fact(DisplayName = "The finding is on the method name line when the signature spans lines")]
    public void Check_ReportsLineOfMethodName()
    {
        string members = """
            [Obsolete]
            void Run(
                int a,
                int b,
                int c,
                int d) { }
            """;

        string result = CheckRunner.Format(new ParameterCountCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal("S13:2", result);
    }
}
