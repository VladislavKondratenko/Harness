using CSharpStyleCheck.Checks.Functions;
using CSharpStyleCheck.Checks.Names;
using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace CSharpStyleCheck.Checks;

/// <summary>
/// C1: a method name starts with a verb from the list; override, explicit implementations, `Main`, tests, handler
/// contract methods (`IEventHandler.Handle`, `ICommandHandler.HandleAsync`), `On*` callbacks of observers (`*Observer`,
/// `*Listener`), `InitializeAsync` of the xUnit `IAsyncLifetime` contract and framework interface implementations
/// (`ILogger.Log`) are skipped.
/// </summary>
internal sealed class MethodVerbCheck : IStyleCheck
{
    private const string Rule = "C1";
    private const string EntryPointName = "Main";
    private const string ObserverCallbackPrefix = "On";
    private const string ObserverTypeSuffix = "Observer";
    private const string ListenerTypeSuffix = "Listener";
    private const string AsyncLifetimeInterfaceName = "IAsyncLifetime";

    // A test is an xUnit attribute or a custom one based on it (`[DatabaseAuditFact]`): the name ends in Fact/Theory.
    private static readonly string[] TestAttributeSuffixes = ["Fact", "Theory"];
    private const string AttributeSuffix = "Attribute";
    private static readonly HashSet<string> AsyncLifetimeMethodNames = ["InitializeAsync", "DisposeAsync"];

    // Generic handler interface → name of its single method: the name is set by the contract, not the implementer.
    private static readonly Dictionary<string, string> HandlerMethodByInterface = new(StringComparer.Ordinal)
    {
        ["IEventHandler"] = "Handle",
        ["ICommandHandler"] = "HandleAsync",
    };

    private readonly LocalVocabulary _vocabulary;

    public MethodVerbCheck(LocalVocabulary vocabulary)
    {
        _vocabulary = vocabulary;
    }

    public IEnumerable<Finding> Check(SourceFile file)
    {
        IEnumerable<MethodDeclarationSyntax> methods = file.Root.DescendantNodes().OfType<MethodDeclarationSyntax>();
        foreach (MethodDeclarationSyntax method in methods)
        {
            string firstWord = NameWords.ExtractFirstWord(method.Identifier.Text);
            if (firstWord.Length == 0 || IsVerb(firstWord) || IsExempt(method))
            {
                continue;
            }

            string message = $"method name `{method.Identifier.Text}` does not start with a verb";
            yield return file.CreateFinding(method.Identifier, Rule, message);
        }
    }

    private bool IsVerb(string word)
    {
        return AllowedVerbs.Contains(word) || _vocabulary.ContainsVerb(word);
    }

    private bool IsExempt(MethodDeclarationSyntax method)
    {
        bool isEntryPoint = method.Identifier.Text == EntryPointName;
        bool isExplicitImplementation = method.ExplicitInterfaceSpecifier is not null;
        bool isOverride = method.Modifiers.Any(SyntaxKind.OverrideKeyword);
        bool isHandler = IsHandlerContract(method);
        bool isObserverCallback = IsObserverCallback(method);
        bool isAsyncLifetime = IsAsyncLifetimeContract(method);
        bool isFrameworkContract = FrameworkContractMethods.IsImplementation(method);
        bool isContract = isHandler || isObserverCallback || isAsyncLifetime || isFrameworkContract;

        return isEntryPoint || isExplicitImplementation || isOverride || isContract || HasTestAttribute(method);
    }

    // C1 exception: an observer callback — `On*` in a `*Observer` / `*Listener` type or one directly implementing
    // such an interface (`IImportProgressObserver.OnRowImported`, `IOperationHistoryListener.OnReplaced`).
    private static bool IsObserverCallback(MethodDeclarationSyntax method)
    {
        string firstWord = NameWords.ExtractFirstWord(method.Identifier.Text);
        if (firstWord != ObserverCallbackPrefix || method.Parent is not TypeDeclarationSyntax type)
        {
            return false;
        }

        IEnumerable<BaseTypeSyntax> baseTypes = type.BaseList?.Types ?? Enumerable.Empty<BaseTypeSyntax>();
        bool isObserverType = IsObserverName(type.Identifier.Text);
        return isObserverType || baseTypes.Any(IsObserverInterface);
    }

    private static bool IsObserverInterface(BaseTypeSyntax baseType)
    {
        TypeSyntax typeName = baseType.Type is QualifiedNameSyntax qualified ? qualified.Right : baseType.Type;
        return typeName is SimpleNameSyntax simple && IsObserverName(simple.Identifier.Text);
    }

    private static bool IsObserverName(string typeName)
    {
        bool isObserver = typeName.EndsWith(ObserverTypeSuffix, StringComparison.Ordinal);
        bool isListener = typeName.EndsWith(ListenerTypeSuffix, StringComparison.Ordinal);
        return isObserver || isListener;
    }

    // C1 exception: `InitializeAsync` / `DisposeAsync` — the xUnit `IAsyncLifetime` contract in test fixtures.
    private static bool IsAsyncLifetimeContract(MethodDeclarationSyntax method)
    {
        if (!AsyncLifetimeMethodNames.Contains(method.Identifier.Text) || method.Parent is not TypeDeclarationSyntax type)
        {
            return false;
        }

        IEnumerable<BaseTypeSyntax> baseTypes = type.BaseList?.Types ?? Enumerable.Empty<BaseTypeSyntax>();
        return baseTypes.Any(IsAsyncLifetimeInterface);
    }

    private static bool IsAsyncLifetimeInterface(BaseTypeSyntax baseType)
    {
        TypeSyntax typeName = baseType.Type is QualifiedNameSyntax qualified ? qualified.Right : baseType.Type;
        return typeName is IdentifierNameSyntax identifier && identifier.Identifier.Text == AsyncLifetimeInterfaceName;
    }

    // C1 exception: `Handle` / `HandleAsync` — contracts of handlers `IEventHandler<T>`, `ICommandHandler<T>` and those
    // named in the project vocabulary (the interface itself and implementations).
    private bool IsHandlerContract(MethodDeclarationSyntax method)
    {
        if (method.Parent is not TypeDeclarationSyntax type)
        {
            return false;
        }

        string methodName = method.Identifier.Text;
        bool isContractDeclaration = IsHandlerMethod(type.Identifier.Text, methodName);
        IEnumerable<BaseTypeSyntax> baseTypes = type.BaseList?.Types ?? Enumerable.Empty<BaseTypeSyntax>();
        bool implementsContract = baseTypes.Any(baseType => IsHandlerInterface(baseType, methodName));
        return isContractDeclaration || implementsContract;
    }

    private bool IsHandlerInterface(BaseTypeSyntax baseType, string methodName)
    {
        TypeSyntax typeName = baseType.Type is QualifiedNameSyntax qualified ? qualified.Right : baseType.Type;
        return typeName is GenericNameSyntax generic && IsHandlerMethod(generic.Identifier.Text, methodName);
    }

    private bool IsHandlerMethod(string interfaceName, string methodName)
    {
        bool isCommon = HandlerMethodByInterface.TryGetValue(interfaceName, out string? declared) && declared == methodName;
        return isCommon || _vocabulary.ContainsHandlerMethod(interfaceName, methodName);
    }

    private static bool HasTestAttribute(MethodDeclarationSyntax method)
    {
        IEnumerable<AttributeSyntax> attributes = method.AttributeLists.SelectMany(list => list.Attributes);
        return attributes.Any(IsTestAttribute);
    }

    private static bool IsTestAttribute(AttributeSyntax attribute)
    {
        string name = attribute.Name switch
        {
            QualifiedNameSyntax qualified => qualified.Right.Identifier.Text,
            SimpleNameSyntax simple => simple.Identifier.Text,
            _ => string.Empty,
        };
        string shortName = name.EndsWith(AttributeSuffix, StringComparison.Ordinal) ? name[..^AttributeSuffix.Length] : name;
        return TestAttributeSuffixes.Any(suffix => shortName.EndsWith(suffix, StringComparison.Ordinal));
    }
}
