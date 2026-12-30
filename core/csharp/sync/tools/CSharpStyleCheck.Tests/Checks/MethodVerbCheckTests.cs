using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Checks.Names;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class MethodVerbCheckTests
{
    [Theory(DisplayName = "Методи без дієслова на початку ловляться")]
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

    [Theory(DisplayName = "Методи з дієсловом зі списку й винятки не ловляться")]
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

    [Theory(DisplayName = "InitializeAsync фікстури з контрактом xUnit IAsyncLifetime не ловиться")]
    [InlineData("class Fixture : IAsyncLifetime { public Task InitializeAsync() => Task.CompletedTask; }")]
    [InlineData("class Fixture : Xunit.IAsyncLifetime { public Task InitializeAsync() => Task.CompletedTask; }")]
    public void Check_AllowsAsyncLifetimeContract(string source)
    {
        string result = CheckRunner.Format(new MethodVerbCheck(LocalVocabulary.Empty), source);

        Assert.Equal(string.Empty, result);
    }

    [Theory(DisplayName = "Методи контрактів обробників (Handle, HandleAsync) не ловляться — ні в інтерфейсі, ні в реалізації")]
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

    [Theory(DisplayName = "Слова зі словника проєкту: дієслово і контракт обробника діють, чужий метод контракту — ні")]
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

    [Theory(DisplayName = "Назва контракту обробника не переноситься на інший інтерфейс чи інший метод")]
    [InlineData("class Handler : IEventHandler<int> { public ValueTask HandleAsync(int value) => default; }", "C1:1")]
    [InlineData("class Handler : ICommandHandler<int> { public void Handle(int value) { } }", "C1:1")]
    [InlineData("class Handler : IOtherHandler<int> { public void Handle(int value) { } }", "C1:1")]
    public void Check_ReportsForeignHandlerNames(string source, string expected)
    {
        string result = CheckRunner.Format(new MethodVerbCheck(LocalVocabulary.Empty), source);

        Assert.Equal(expected, result);
    }

    [Theory(DisplayName = "Реалізація методу фреймворку (неявна чи явна) не ловиться, такий самий метод без інтерфейсу — ловиться")]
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
