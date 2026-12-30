using Xunit;
using CSharpStyleCheck.Checks.Arguments;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks;

public sealed class LambdaBodyExemptionTests
{
    private const string NestedQueryBody = "orders.Where(order => Has(order.Statuses.Where(status => status.IsActive).Any()));";
    private const string BlockBuilderBody = "services.AddOptions(options => { options.Use(Build(a) + 1); });";

    [Theory(DisplayName = "In exempt files S22 is not checked inside lambda bodies")]
    [InlineData("src/Shop.Data/Repositories/OrderQueries.cs")]
    [InlineData("src/Shop.Data/Repositories/Orders/OrderReader.cs")]
    [InlineData("src/Shop.Data/OrderRepository.cs")]
    [InlineData("src/Shop.Data/OrderBulkRepository.cs")]
    [InlineData("src/Shop.Data/Configurations/OrderConfiguration.cs")]
    [InlineData("src/Shop.Api/Registrations.cs")]
    [InlineData("src/Shop.Api/Program.cs")]
    [InlineData("src/Shop.Data/ServiceCollectionExtensions.cs")]
    [InlineData("Extensions.cs")]
    [InlineData("src\\Shop.Data\\Repositories\\OrderQueries.cs")]
    public void Check_SkipsLambdaBodies_InExemptFiles(string path)
    {
        string nested = CheckRunner.Format(new ArgumentActionCheck(), SampleSource.BuildMethodSource(NestedQueryBody), path);
        string block = CheckRunner.Format(new ArgumentActionCheck(), SampleSource.BuildMethodSource(BlockBuilderBody), path);

        Assert.Equal(string.Empty, nested);
        Assert.Equal(string.Empty, block);
    }

    [Theory(DisplayName = "The same code in another file is caught")]
    [InlineData("src/Shop.Data/OrderService.cs")]
    [InlineData("src/Shop.Data/Repository.cs.txt")]
    [InlineData("src/Shop.Data/RepositoriesHelper.cs")]
    [InlineData("src/Shop.Data/MyProgram.cs")]
    [InlineData("Sample.cs")]
    public void Check_ReportsLambdaBodies_InOtherFiles(string path)
    {
        string nested = CheckRunner.Format(new ArgumentActionCheck(), SampleSource.BuildMethodSource(NestedQueryBody), path);
        string block = CheckRunner.Format(new ArgumentActionCheck(), SampleSource.BuildMethodSource(BlockBuilderBody), path);

        Assert.Equal("S22:1", nested);
        Assert.Equal("S22:1", block);
    }

    [Fact(DisplayName = "In an exempt file, arguments outside a lambda body are still checked")]
    public void Check_ReportsArgumentsOutsideLambdaBodies_InExemptFiles()
    {
        string body = "rows.AddRange(stems.Select(stem => stem.Name));";

        string result = CheckRunner.Format(new ArgumentActionCheck(), SampleSource.BuildMethodSource(body), "Registrations.cs");

        Assert.Equal("S22:1", result);
    }
}
