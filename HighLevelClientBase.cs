namespace GHL.NET;

/// <summary>
/// Base class for all generated HighLevel API clients.
/// Provides OAuth2 bearer-token authentication, the base URL and a hook
/// for customizing each outgoing request.
/// </summary>
public abstract class HighLevelClientBase : System.Net.Http.HttpClient
{
    /// <summary>Default base URL for the HighLevel API.</summary>
    public const string DefaultBaseUrl = "https://services.leadconnectorhq.com";

    /// <summary>
    /// Parameterless constructor used by the NSwag-generated clients
    /// (they take an <see cref="System.Net.Http.HttpClient"/> and set
    /// <see cref="BaseUrl"/> themselves). Set the bearer token afterwards via
    /// <see cref="SetAccessToken"/> or <c>DefaultRequestHeaders.Authorization</c>.
    /// </summary>
    protected HighLevelClientBase()
    {
        BaseUrl = DefaultBaseUrl;
    }

    /// <summary>
    /// Creates a client that authenticates with the given OAuth2 access token.
    /// </summary>
    /// <param name="accessToken">The OAuth2 access token sent as a bearer token.</param>
    /// <param name="baseUrl">Optional base URL override (defaults to <see cref="DefaultBaseUrl"/>).</param>
    protected HighLevelClientBase(string accessToken, string? baseUrl = null)
        : this()
    {
        if (baseUrl != null)
        {
            BaseUrl = baseUrl;
        }
        SetAccessToken(accessToken);
    }

    /// <summary>The base URL used for all requests made by this client.</summary>
    public string BaseUrl { get; set; }

    /// <summary>
    /// Sets the OAuth2 bearer token used for authentication.
    /// </summary>
    /// <param name="accessToken">The OAuth2 access token.</param>
    public void SetAccessToken(string accessToken)
    {
        DefaultRequestHeaders.Authorization =
            new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", accessToken);
    }

    /// <summary>
    /// Copies the bearer token set on the client onto an outgoing request.
    /// The NSwag-generated clients send through the <see cref="System.Net.Http.HttpClient"/>
    /// they were injected with, whose default headers would not carry the token
    /// set via <see cref="SetAccessToken"/>; their generated PrepareRequest hooks
    /// call this to forward it.
    /// </summary>
    internal static void ForwardAuthorization(HighLevelClientBase owner, System.Net.Http.HttpRequestMessage request)
    {
        var auth = owner.DefaultRequestHeaders.Authorization;
        if (auth != null && request.Headers.Authorization == null)
        {
            request.Headers.TryAddWithoutValidation("Authorization", auth.ToString());
        }
    }

    /// <summary>
    /// Hook called for every outgoing request before it is sent.
    /// Override to add custom headers (e.g. <c>Version</c>) or logging.
    /// </summary>
    /// <param name="request">The request being sent.</param>
    protected virtual void OnBeforeSendRequest(System.Net.Http.HttpRequestMessage request)
    {
    }
}