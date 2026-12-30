using Xunit;
using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class LocalFunctionCheckTests
{
    [Theory(DisplayName = "A method inside a method is a finding, a private class method and a short lambda are not")]
    [InlineData("void Run() { Save(); void Save() { } }", "S32:1")]
    [InlineData("void Run() { Save(); static void Save() { } }", "S32:1")]
    [InlineData("void Run() { Save(); async Task Save() { await Do(); } }", "S32:1")]
    [InlineData("void Run() { Save(); } void Save() { }", "")]
    [InlineData("void Run() { Do(token => Save(token)); }", "")]
    public void Check_ReportsLocalFunctions(string members, string expected)
    {
        string result = CheckRunner.Format(new LocalFunctionCheck(), SampleSource.BuildClassSource(members));

        Assert.Equal(expected, result);
    }
}
