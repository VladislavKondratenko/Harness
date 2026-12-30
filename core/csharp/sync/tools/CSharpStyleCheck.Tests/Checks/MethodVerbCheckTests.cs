using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Checks.Names;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class MethodVerbCheckTests
{
    [Theory(DisplayName = "Methods not starting with a verb are caught")]
    [InlineData("void Orders() { }", "C1:1")]
    [InlineData("void Process() { }", "C1:1")]
    [InlineData("void Handle() { }", "C1:1")]
    [InlineData("void order() { }", "C1:1")]
    [InlineData("int Calculation() => 1;", "C1:1")]
    [InlineData("static int _hidden() => 1;", "C1:1")]
    [InlineData("void Run() { void Local() { } }", "")]
    public void Check_ReportsMethodsWithoutVerb(string members, string expected)
    {
        string result = CheckRunner.Format(new MethodVerbCheck(LocalVocabulary.Empty), SampleSource.BuildClassSource(members));

        Assert.Equal(expected, result);
    }

    [Theory(DisplayName = "Methods with a verb from the list and exceptions are not caught")]
    [InlineData("void LoadOrders() { }")]
    [InlineData("bool IsActive() => true;")]
    [InlineData("bool HasValue() => true;")]
    [InlineData("bool TryParse() => true;")]
    [InlineData("void Draw() { }")]
    [InlineData("ValueTask LoadAsync() => default;")]
    [InlineData("int GetOrCreate() => 1;")]
    [InlineData("void Estimate_WhenMaterialsLate() { }")]
    [InlineData("void Register() { }")]
    [InlineData("void Dispose() { }")]
    [InlineData("public override string ToString() => string.Empty;")]
    [InlineData("static void Main() { }")]
    [InlineData("[Fact] void Order_WhenLate() { }")]
    [InlineData("""[Fact(DisplayName = "x")] void Order_WhenLate() { }""")]
    [InlineData("[Theory] void Scheduling_Cases() { }")]
    [InlineData("[Xunit.Fact] void Anything() { }")]
    [InlineData("void IDisposable.Release() { }")]
    [InlineData("public static Sample operator +(Sample left, Sample right) => left;")]
    [InlineData("Sample() { }")]
    public void Check_AllowsVerbsAndExemptMethods(string members)
    {
        string result = CheckRunner.Format(new MethodVerbCheck(LocalVocabulary.Empty), SampleSource.BuildClassSource(members));

        Assert.Equal(string.Empty, result);
    }

    [Theory(DisplayName = "InitializeAsync of a fixture with the xUnit IAsyncLifetime contract is not caught")]
    [InlineData("class Fixture : IAsyncLifetime { public Task InitializeAsync() => Task.CompletedTask; }")]
    [InlineData("class Fixture : Xunit.IAsyncLifetime { public Task InitializeAsync() => Task.CompletedTask; }")]
    public void Check_AllowsAsyncLifetimeContract(string source)
    {
        string result = CheckRunner.Format(new MethodVerbCheck(LocalVocabulary.Empty), source);

        Assert.Equal(string.Empty, result);
    }

    [Theory(DisplayName = "Handler contract methods (Handle, HandleAsync) are not caught, in the interface or the implementation")]
    [InlineData("interface IEventHandler<T> { void Handle(T value); }")]
    [InlineData("class Handler : IEventHandler<int> { public void Handle(int value) { } }")]
    [InlineData("interface ICommandHandler<T> { ValueTask HandleAsync(T value); }")]
    [InlineData("class Handler : ICommandHandler<int> { public ValueTask HandleAsync(int value) => default; }")]
    [InlineData("class Handler : Tools.ICommandHandler<int> { public ValueTask HandleAsync(int value) => default; }")]
    public void Check_AllowsHandlerContracts(string source)
    {
        string result = CheckRunner.Format(new MethodVerbCheck(LocalVocabulary.Empty), source);

        Assert.Equal(string.Empty, result);
    }

    [Theory(DisplayName = "Project vocabulary: verb and handler contract apply, other contract methods do not")]
    [InlineData("class Sample { void ShipOrders() { } }", "")]
    [InlineData("class Handler : IToolHandler<int> { public ValueTask HandleAsync(int value) => default; }", "")]
    [InlineData("class Handler : IToolHandler<int> { public void Handle(int value) { } }", "C1:1")]
    [InlineData("class Sample { void Orders() { } }", "C1:1")]
    public void Check_UsesLocalVocabulary(string source, string expected)
    {
        LocalVocabulary vocabulary = new() { Verbs = ["ship"], HandlerMethods = ["IToolHandler.HandleAsync"] };

        string result = CheckRunner.Format(new MethodVerbCheck(vocabulary), source);

        Assert.Equal(expected, result);
    }

    [Theory(DisplayName = "A handler contract name does not carry over to another interface or method")]
    [InlineData("class Handler : IEventHandler<int> { public ValueTask HandleAsync(int value) => default; }", "C1:1")]
    [InlineData("class Handler : ICommandHandler<int> { public void Handle(int value) { } }", "C1:1")]
    [InlineData("class Handler : IOtherHandler<int> { public void Handle(int value) { } }", "C1:1")]
    public void Check_ReportsForeignHandlerNames(string source, string expected)
    {
        string result = CheckRunner.Format(new MethodVerbCheck(LocalVocabulary.Empty), source);

        Assert.Equal(expected, result);
    }

    [Theory(DisplayName = "A framework method implementation (implicit or explicit) is not caught, the same method without it is")]
    [InlineData("class Logger : ILogger { public void Log<T>(int level, T state) { } }", "")]
    [InlineData("class Logger : Microsoft.Extensions.Logging.ILogger { public void Log<T>(int level, T state) { } }", "")]
    [InlineData("class Logger : ILogger { void ILogger.Log<T>(int level, T state) { } }", "")]
    [InlineData("class Logger { public void Log(string text) { } }", "C1:1")]
    [InlineData("class Guard : IAsyncActionFilter { public Task OnActionExecutionAsync(int context, int next) { } }", "")]
    [InlineData("class Denied : IAuthorizationMiddlewareResultHandler { public Task HandleAsync(int next, int context) { } }", "")]
    [InlineData("class Denied { public Task HandleAsync(int next, int context) { } }", "C1:1")]
    public void Check_AllowsFrameworkContracts(string source, string expected)
    {
        string result = CheckRunner.Format(new MethodVerbCheck(LocalVocabulary.Empty), source);

        Assert.Equal(expected, result);
    }
}
