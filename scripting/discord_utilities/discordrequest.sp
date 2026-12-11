methodmap DiscordRequest < Handle
{
	public DiscordRequest(const char[] url, EHTTPMethod method)
	{
		Handle request = SteamWorks_CreateHTTPRequest(method, url);
		return view_as<DiscordRequest>(request);
	}

	public void SetJsonBody(Handle hJson)
	{
		static char stringJson[16384];
		stringJson[0] = '\0';
		if (hJson != null)
		{
			json_dump(hJson, stringJson, sizeof(stringJson), 0, true);
		}
		SteamWorks_SetHTTPRequestRawPostBody(this, "application/json; charset=UTF-8", stringJson, strlen(stringJson));
		delete hJson;
	}

	public void SetJsonBodyEx(Handle hJson)
	{
		static char stringJson[16384];
		stringJson[0] = '\0';
		if (hJson != null)
		{
			json_dump(hJson, stringJson, sizeof(stringJson), 0, true);
		}
		SteamWorks_SetHTTPRequestRawPostBody(this, "application/json; charset=UTF-8", stringJson, strlen(stringJson));
	}

	property int Timeout
	{
		public set(int timeout)
		{
			SteamWorks_SetHTTPRequestNetworkActivityTimeout(this, timeout);
		}
	}

	public void SetCallbacks(SteamWorksHTTPRequestCompleted OnComplete, SteamWorksHTTPDataReceived DataReceived)
	{
		SteamWorks_SetHTTPCallbacks(this, OnComplete, HeadersReceived, DataReceived);
	}

	public void SetContentSize()
	{
		SteamWorks_SetHTTPRequestHeaderValue(this, "Content-Length", "0");
	}

	public void SetContextValue(any data1, any data2)
	{
		SteamWorks_SetHTTPRequestContextValue(this, data1, data2);
	}

	public void SetData(any data1, const char[] route)
	{
		SteamWorks_SetHTTPRequestContextValue(this, data1, UrlToDP(route));
	}

	public void SetBot(DiscordBot bawt)
	{
		BuildAuthHeader(this, bawt);
	}

	public void Send(const char[] route)
	{
		DiscordSendRequest(this, route);
	}
}

public int HeadersReceived(Handle request, bool failure, any data, any datapack)
{
	DataPack dp = view_as<DataPack>(datapack);
	if (failure || dp == null)
	{
		delete dp;
		return 0;
	}

	char xRateLimit[16];
	char xRateLeft[16];
	char xRateReset[32];

	bool hasLimit = SteamWorks_GetHTTPResponseHeaderValue(request, "X-RateLimit-Limit", xRateLimit, sizeof(xRateLimit));
	bool hasLeft = SteamWorks_GetHTTPResponseHeaderValue(request, "X-RateLimit-Remaining", xRateLeft, sizeof(xRateLeft));
	bool hasReset = SteamWorks_GetHTTPResponseHeaderValue(request, "X-RateLimit-Reset", xRateReset, sizeof(xRateReset));

	char route[128];
	dp.Reset();
	dp.ReadString(route, sizeof(route));
	delete dp;

	int reset = StringToInt(xRateReset);
	int now = GetTime();
	if (reset > now + 3)
	{
		reset = now + 3;
	}

	if (hasLimit && hasLeft && hasReset)
	{
		g_smRateReset.SetValue(route, reset);
		g_smRateLeft.SetValue(route, StringToInt(xRateLeft));
		g_smRateLimit.SetValue(route, StringToInt(xRateLimit));
	}
	else
	{
		g_smRateReset.SetValue(route, -1);
		g_smRateLeft.SetValue(route, -1);
		g_smRateLimit.SetValue(route, -1);
	}

	return 0;
}

public DataPack UrlToDP(const char[] url)
{
	DataPack dp = new DataPack();
	dp.WriteString(url);
	return dp;
}

stock void BuildAuthHeader(Handle request, DiscordBot bawt)
{
	static char buffer[256];
	static char token[196];
	JsonObjectGetString(bawt, "token", token, sizeof(token));
	FormatEx(buffer, sizeof(buffer), "Bot %s", token);
	SteamWorks_SetHTTPRequestHeaderValue(request, "Authorization", buffer);
}

public void DiscordSendRequest(Handle request, const char[] route)
{
	int time = GetTime();
	int resetTime = 0;
	int defLimit = 1;

	if (!g_smRateLimit.GetValue(route, defLimit))
	{
		defLimit = 1;
	}

	bool exists = g_smRateReset.GetValue(route, resetTime);

	if (!exists)
	{
		g_smRateReset.SetValue(route, time + 5);
		g_smRateLeft.SetValue(route, defLimit - 1);
		SteamWorks_SendHTTPRequest(request);
		return;
	}

	if (resetTime == -1)
	{
		/* No rate limit headers were returned for this route */
		SteamWorks_SendHTTPRequest(request);
		return;
	}

	if (time > resetTime)
	{
		g_smRateLeft.SetValue(route, defLimit - 1);
		SteamWorks_SendHTTPRequest(request);
		return;
	}

	int left = 0;
	g_smRateLeft.GetValue(route, left);
	if (left <= 0)
	{
		float remaining = float(resetTime - time) + 1.0;
		if (remaining < 1.0)
		{
			remaining = 1.0;
		}
		DataPack dp = new DataPack();
		dp.WriteCell(request);
		dp.WriteString(route);
		CreateTimer(remaining, SendRequestAgain, dp, TIMER_FLAG_NO_MAPCHANGE);
	}
	else
	{
		left--;
		g_smRateLeft.SetValue(route, left);
		SteamWorks_SendHTTPRequest(request);
	}
}
