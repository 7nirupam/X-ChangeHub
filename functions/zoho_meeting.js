const admin = require("firebase-admin");
const {onCall, HttpsError} = require("firebase-functions/https");
const {defineSecret, defineString} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");

// Firebase Secrets for Zoho OAuth & Meeting Org
const zohoClientId = defineSecret("ZOHO_CLIENT_ID");
const zohoClientSecret = defineSecret("ZOHO_CLIENT_SECRET");
const zohoRefreshToken = defineSecret("ZOHO_REFRESH_TOKEN");
const zohoZsoid = defineSecret("ZOHO_ZSOID");

// Non-secret runtime parameters (India Data Center defaults)
const zohoXZsource = defineString("ZOHO_X_ZSOURCE", {default: "XChangeHub"});
const zohoAccountsDomain = defineString("ZOHO_ACCOUNTS_DOMAIN", {
  default: "accounts.zoho.in",
});
const zohoMeetingDomain = defineString("ZOHO_MEETING_DOMAIN", {
  default: "meeting.zoho.in",
});

const TOKEN_EXPIRY_BUFFER_MS = 60 * 1000;
const DEFAULT_TIMEZONE = "Asia/Kolkata";
const DEFAULT_DURATION_MINUTES = 60;
const MAX_DURATION_MINUTES = 480;
const ALLOWED_CREATE_STATUSES = new Set(["pending", "accepted", "inProgress"]);

/**
 * Normalizes a host/domain string by removing scheme and trailing slashes.
 * @param {string} rawDomain
 * @param {string} fallback
 * @return {string}
 */
function normalizeDomain(rawDomain, fallback) {
  if (typeof rawDomain !== "string" || !rawDomain.trim()) {
    return fallback;
  }
  return rawDomain.trim()
      .replace(/^https?:\/\//i, "")
      .replace(/\/+$/, "");
}

/**
 * Formats an ISO timestamp or Date into Zoho Meeting's required
 * `"MMM dd, yyyy hh:mm a"` format in the target timezone.
 * @param {string|Date|undefined} inputTime
 * @param {string} timezone
 * @param {Function} nowFn
 * @return {string}
 */
function formatZohoStartTime(inputTime, timezone, nowFn) {
  let dateObj;
  if (inputTime === undefined || inputTime === null || inputTime === "") {
    const baseMs = typeof nowFn === "function" ? nowFn() : Date.now();
    dateObj = new Date(baseMs + 5 * 60 * 1000);
  } else if (inputTime instanceof Date) {
    dateObj = inputTime;
  } else if (typeof inputTime === "string") {
    dateObj = new Date(inputTime);
  } else {
    throw new HttpsError("invalid-argument", "Invalid startTime format");
  }

  if (Number.isNaN(dateObj.getTime())) {
    throw new HttpsError("invalid-argument", "Invalid startTime timestamp");
  }

  const tz = timezone || DEFAULT_TIMEZONE;
  const formatter = new Intl.DateTimeFormat("en-US", {
    timeZone: tz,
    month: "short",
    day: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
    hour12: true,
  });

  const parts = formatter.formatToParts(dateObj);
  const map = {};
  for (let i = 0; i < parts.length; i++) {
    map[parts[i].type] = parts[i].value;
  }
  const dayPeriod = (map.dayPeriod || "AM").toUpperCase();
  return `${map.month} ${map.day}, ${map.year} ` +
    `${map.hour}:${map.minute} ${dayPeriod}`;
}

/**
 * Reads safe JSON from a Fetch Response without throwing on empty bodies.
 * @param {Response} response
 * @return {Promise<Object|null>}
 */
async function safeParseJson(response) {
  try {
    const text = await response.text();
    if (!text) {
      return null;
    }
    return JSON.parse(text);
  } catch (err) {
    return null;
  }
}

/**
 * Extracts a safe, secret-free error label from an HTTP error payload.
 * @param {Object|null} body
 * @param {number} status
 * @return {string}
 */
function extractSafeErrorLabel(body, status) {
  if (body && typeof body === "object") {
    const candidate = body.error || body.code || body.message;
    if (candidate && typeof candidate === "string") {
      return `HTTP ${status}: ${candidate.slice(0, 120)}`;
    }
  }
  return `HTTP ${status}`;
}

/**
 * Ensures Firebase Admin is initialized and returns Firestore instance.
 * @return {FirebaseFirestore.Firestore}
 */
function getDefaultFirestore() {
  if (!admin.apps.length) {
    admin.initializeApp();
  }
  return admin.firestore();
}

/**
 * Factory creating Zoho Meeting service and callable handlers with
 * injectable dependencies for clean local unit testing.
 * @param {Object} [deps]
 * @return {Object}
 */
function createZohoMeetingHandlers(deps) {
  const options = deps || {};
  const getDb = options.getDb || getDefaultFirestore;
  const fetchImpl = options.fetchImpl || global.fetch;
  const log = options.logger || logger;
  const nowFn = options.now || (() => Date.now());
  const retryDelayMs = typeof options.retryDelayMs === "number" ?
    options.retryDelayMs :
    200;

  const getConfig = options.getConfig || (() => ({
    clientId: zohoClientId.value().trim(),
    clientSecret: zohoClientSecret.value().trim(),
    refreshToken: zohoRefreshToken.value().trim(),
    zsoid: zohoZsoid.value().trim(),
    xZsource: zohoXZsource.value().trim() || "XChangeHub",
    accountsDomain: normalizeDomain(
        zohoAccountsDomain.value(),
        "accounts.zoho.in",
    ),
    meetingDomain: normalizeDomain(
        zohoMeetingDomain.value(),
        "meeting.zoho.in",
    ),
  }));

  // Per-instance in-memory cache (safe across warm invocations)
  const tokenCache = {
    accessToken: null,
    expiresAtMs: 0,
    inFlightPromise: null,
    zuid: null,
    resolvedMeetingDomain: null,
  };

  /**
   * Clears cached access token (used on 401 or test isolation).
   */
  function clearTokenCache() {
    tokenCache.accessToken = null;
    tokenCache.expiresAtMs = 0;
    tokenCache.inFlightPromise = null;
  }

  /**
   * Validates required Zoho configuration without exposing secret values.
   * @return {Object}
   */
  function requireConfig() {
    const cfg = getConfig();
    const missing = [];
    if (!cfg.clientId) missing.push("ZOHO_CLIENT_ID");
    if (!cfg.clientSecret) missing.push("ZOHO_CLIENT_SECRET");
    if (!cfg.refreshToken) missing.push("ZOHO_REFRESH_TOKEN");
    if (!cfg.zsoid) missing.push("ZOHO_ZSOID");
    if (!cfg.xZsource) missing.push("ZOHO_X_ZSOURCE");

    if (missing.length > 0) {
      log.error("Missing Zoho configuration keys", {missing});
      throw new HttpsError(
          "failed-precondition",
          "Zoho Meeting backend is not fully configured.",
      );
    }

    return {
      clientId: cfg.clientId,
      clientSecret: cfg.clientSecret,
      refreshToken: cfg.refreshToken,
      zsoid: cfg.zsoid,
      xZsource: cfg.xZsource,
      accountsDomain: normalizeDomain(cfg.accountsDomain, "accounts.zoho.in"),
      meetingDomain: normalizeDomain(cfg.meetingDomain, "meeting.zoho.in"),
    };
  }

  /**
   * Obtains a valid Zoho access token, refreshing with single-flight locking
   * and expiry buffering.
   * @param {Object} cfg
   * @param {boolean} [forceRefresh]
   * @return {Promise<string>}
   */
  async function getAccessToken(cfg, forceRefresh) {
    const currentNow = nowFn();
    if (
      !forceRefresh &&
      tokenCache.accessToken &&
      currentNow < tokenCache.expiresAtMs
    ) {
      return tokenCache.accessToken;
    }

    if (tokenCache.inFlightPromise) {
      return tokenCache.inFlightPromise;
    }

    tokenCache.inFlightPromise = (async () => {
      const tokenUrl = `https://${cfg.accountsDomain}/oauth/v2/token`;
      const bodyParams = new URLSearchParams({
        refresh_token: cfg.refreshToken,
        client_id: cfg.clientId,
        client_secret: cfg.clientSecret,
        grant_type: "refresh_token",
      });

      let lastErr;
      for (let attempt = 0; attempt < 2; attempt++) {
        try {
          const resp = await fetchImpl(tokenUrl, {
            method: "POST",
            headers: {
              "Content-Type": "application/x-www-form-urlencoded",
              "User-Agent": "XChangeHub-FirebaseBackend/1.0",
            },
            body: bodyParams.toString(),
          });

          const payload = await safeParseJson(resp);

          if (!resp.ok || (payload && payload.error)) {
            const label = extractSafeErrorLabel(payload, resp.status);
            if (resp.status >= 500 && attempt === 0) {
              lastErr = new Error(label);
              if (retryDelayMs > 0) {
                await new Promise((r) => setTimeout(r, retryDelayMs));
              }
              continue;
            }
            log.error("Zoho token refresh failed", {status: resp.status});
            throw new HttpsError(
                "internal",
                "Failed to authenticate with Zoho Meeting service.",
            );
          }

          if (!payload || typeof payload.access_token !== "string" ||
              !payload.access_token.trim()) {
            log.error("Zoho token refresh missing access_token");
            throw new HttpsError(
                "internal",
                "Invalid authentication response from Zoho.",
            );
          }

          const expiresInSec = Number(payload.expires_in) || 3600;
          const ttlMs = Math.max(
              30 * 1000,
              (expiresInSec * 1000) - TOKEN_EXPIRY_BUFFER_MS,
          );

          tokenCache.accessToken = payload.access_token.trim();
          tokenCache.expiresAtMs = nowFn() + ttlMs;
          return tokenCache.accessToken;
        } catch (err) {
          if (err instanceof HttpsError) {
            throw err;
          }
          lastErr = err;
          if (attempt === 0 && retryDelayMs > 0) {
            await new Promise((r) => setTimeout(r, retryDelayMs));
          }
        }
      }

      log.error("Zoho token refresh network error", {
        message: lastErr ? lastErr.message : "unknown",
      });
      throw new HttpsError(
          "unavailable",
          "Unable to reach Zoho authentication service.",
      );
    })();

    try {
      return await tokenCache.inFlightPromise;
    } finally {
      tokenCache.inFlightPromise = null;
    }
  }

  /**
   * Executes a Zoho Meeting API v2 HTTP request with Authorization and
   * X-ZSOURCE headers, automatic 401 token refresh retry, and optional
   * 5xx retry for idempotent methods.
   * @param {Object} cfg
   * @param {string} method
   * @param {string} path
   * @param {Object} [jsonBody]
   * @return {Promise<Object>}
   */
  async function zohoMeetingRequest(cfg, method, path, jsonBody) {
    const domain = tokenCache.resolvedMeetingDomain || cfg.meetingDomain;
    const url = `https://${domain}/api/v2${path}`;
    const isIdempotent = method === "GET" || method === "DELETE";

    let refreshedOn401 = false;
    let forceTokenRefresh = false;
    const maxAttempts = isIdempotent ? 3 : 2;

    for (let attempt = 0; attempt < maxAttempts; attempt++) {
      const accessToken = await getAccessToken(cfg, forceTokenRefresh);
      forceTokenRefresh = false;
      const headers = {
        "Authorization": `Zoho-oauthtoken ${accessToken}`,
        "X-ZSOURCE": cfg.xZsource,
        "Content-Type": "application/json;charset=UTF-8",
        "Accept": "application/json",
      };

      let resp;
      try {
        resp = await fetchImpl(url, {
          method,
          headers,
          body: jsonBody ? JSON.stringify(jsonBody) : undefined,
        });
      } catch (netErr) {
        if (isIdempotent && attempt < maxAttempts - 1) {
          if (retryDelayMs > 0) {
            await new Promise((r) => setTimeout(r, retryDelayMs));
          }
          continue;
        }
        log.error("Zoho Meeting API network failure", {
          method,
          path,
          error: netErr.message,
        });
        throw new HttpsError(
            "unavailable",
            "Zoho Meeting service is temporarily unavailable.",
        );
      }

      if (resp.status === 401 && !refreshedOn401) {
        clearTokenCache();
        refreshedOn401 = true;
        forceTokenRefresh = true;
        continue;
      }

      if (resp.status >= 500 && isIdempotent && attempt < maxAttempts - 1) {
        if (retryDelayMs > 0) {
          await new Promise((r) => setTimeout(r, retryDelayMs));
        }
        continue;
      }

      const data = await safeParseJson(resp);
      return {status: resp.status, data};
    }

    throw new HttpsError(
        "unavailable",
        "Zoho Meeting request failed after retries.",
    );
  }

  /**
   * Resolves presenter ZUID (and regional redirectionServer) via
   * GET /api/v2/user.json, cached per instance.
   * @param {Object} cfg
   * @return {Promise<string>}
   */
  async function getPresenterZuid(cfg) {
    if (tokenCache.zuid) {
      return tokenCache.zuid;
    }

    const res = await zohoMeetingRequest(cfg, "GET", "/user.json");
    if (res.status !== 200 || !res.data || !res.data.userDetails) {
      log.error("Failed to fetch Zoho Meeting user details", {
        status: res.status,
      });
      throw new HttpsError(
          "internal",
          "Failed to resolve Zoho Meeting host details.",
      );
    }

    const details = res.data.userDetails;
    if (!details.zuid) {
      throw new HttpsError(
          "internal",
          "Zoho Meeting user details missing presenter zuid.",
      );
    }

    tokenCache.zuid = String(details.zuid);
    if (details.redirectionServer) {
      tokenCache.resolvedMeetingDomain = normalizeDomain(
          details.redirectionServer,
          cfg.meetingDomain,
      );
    }
    return tokenCache.zuid;
  }

  /**
   * Loads and validates the skill_exchanges document.
   * @param {string} exchangeId
   * @return {Promise<{ref: Object, data: Object}>}
   */
  async function loadExchangeOrThrow(exchangeId) {
    if (typeof exchangeId !== "string" || !exchangeId.trim() ||
        exchangeId.includes("/")) {
      throw new HttpsError(
          "invalid-argument",
          "A valid exchangeId is required.",
      );
    }

    const db = getDb();
    const ref = db.collection("skill_exchanges").doc(exchangeId.trim());
    const snap = await ref.get();

    if (!snap.exists) {
      throw new HttpsError("not-found", "Skill exchange not found.");
    }

    const data = snap.data() || {};
    return {ref, data};
  }

  /**
   * Fetches session details from Zoho Meeting GET /{zsoid}/sessions/{key}.json.
   * @param {Object} cfg
   * @param {string} meetingKey
   * @return {Promise<Object|null>}
   */
  async function fetchZohoSession(cfg, meetingKey) {
    const safeKey = encodeURIComponent(String(meetingKey));
    const res = await zohoMeetingRequest(
        cfg,
        "GET",
        `/${encodeURIComponent(cfg.zsoid)}/sessions/${safeKey}.json`,
    );

    if (res.status === 404) {
      return null;
    }

    if (res.status !== 200 || !res.data || !res.data.session) {
      log.error("Failed to retrieve Zoho Meeting session", {
        status: res.status,
      });
      throw new HttpsError(
          "internal",
          "Unable to retrieve Zoho Meeting details.",
      );
    }

    return res.data.session;
  }

  /**
   * Callable: Creates (or returns existing) Zoho Meeting for an exchange.
   * Only `teacherId` is authorized to create and receive `startUrl`.
   * @param {Object} request
   * @return {Promise<Object>}
   */
  async function createZohoMeetingHandler(request) {
    if (!request || !request.auth || !request.auth.uid) {
      throw new HttpsError(
          "unauthenticated",
          "Authentication required to create a Zoho Meeting.",
      );
    }

    const callerUid = request.auth.uid;
    const payload = request.data || {};
    const exchangeId = payload.exchangeId;

    const {ref, data: exchange} = await loadExchangeOrThrow(exchangeId);

    if (exchange.teacherId !== callerUid) {
      throw new HttpsError(
          "permission-denied",
          "Only the exchange teacher/mentor can create a Zoho Meeting.",
      );
    }

    if (exchange.status && !ALLOWED_CREATE_STATUSES.has(exchange.status)) {
      throw new HttpsError(
          "failed-precondition",
          `Cannot create meeting for exchange in status '${exchange.status}'.`,
      );
    }

    const cfg = requireConfig();

    // Idempotency: reuse existing valid meeting if already created
    if (exchange.zohoMeetingKey) {
      const existingSession = await fetchZohoSession(
          cfg,
          String(exchange.zohoMeetingKey),
      );
      if (existingSession && existingSession.joinLink) {
        return {
          success: true,
          reused: true,
          exchangeId: exchange.id || exchangeId.trim(),
          meetingKey: String(existingSession.meetingKey ||
            exchange.zohoMeetingKey),
          meetingProvider: "zoho",
          sessionType: "zoho_meet",
          role: "host",
          joinUrl: existingSession.joinLink,
          startUrl: existingSession.startLink || null,
        };
      }
    }

    const topicInput = typeof payload.topic === "string" ?
      payload.topic.trim() :
      "";
    const skillName = exchange.skillRequested || "Skill Exchange";
    const topic = topicInput || `XchangeHub Session: ${skillName}`;
    const agenda = typeof payload.agenda === "string" && payload.agenda.trim() ?
      payload.agenda.trim() :
      `Skill Exchange between ${exchange.teacherName || "Mentor"} ` +
        `and ${exchange.requesterName || "Learner"}`;

    let durationMin = DEFAULT_DURATION_MINUTES;
    if (payload.durationMinutes !== undefined &&
        payload.durationMinutes !== null) {
      durationMin = Number(payload.durationMinutes);
    } else if (exchange.duration) {
      durationMin = Number(exchange.duration);
    }
    if (!Number.isFinite(durationMin) || durationMin < 5 ||
        durationMin > MAX_DURATION_MINUTES) {
      throw new HttpsError(
          "invalid-argument",
          `durationMinutes must be between 5 and ${MAX_DURATION_MINUTES}.`,
      );
    }

    const timezone = typeof payload.timezone === "string" &&
      payload.timezone.trim() ?
      payload.timezone.trim() :
      DEFAULT_TIMEZONE;
    const startTimeInput = payload.startTime || exchange.scheduledTime;
    const formattedStartTime = formatZohoStartTime(
        startTimeInput,
        timezone,
        nowFn,
    );

    const presenterZuid = await getPresenterZuid(cfg);

    const createBody = {
      session: {
        topic: topic.slice(0, 200),
        agenda: agenda.slice(0, 500),
        presenter: presenterZuid,
        startTime: formattedStartTime,
        duration: Math.round(durationMin * 60 * 1000),
        timezone,
      },
    };

    const createRes = await zohoMeetingRequest(
        cfg,
        "POST",
        `/${encodeURIComponent(cfg.zsoid)}/sessions.json`,
        createBody,
    );

    if ((createRes.status !== 200 && createRes.status !== 201) ||
        !createRes.data || !createRes.data.session) {
      log.error("Zoho Meeting creation failed", {status: createRes.status});
      throw new HttpsError(
          "internal",
          "Failed to schedule Zoho Meeting session.",
      );
    }

    const session = createRes.data.session;
    if (!session.meetingKey || !session.joinLink) {
      log.error("Zoho Meeting response missing meetingKey or joinLink");
      throw new HttpsError(
          "internal",
          "Zoho Meeting response was incomplete.",
      );
    }

    const meetingKey = String(session.meetingKey);

    // Store ONLY non-sensitive participant metadata on skill_exchanges;
    // never store startLink in Firestore.
    await ref.update({
      sessionType: "zoho_meet",
      zohoMeetingKey: meetingKey,
      meetingLink: session.joinLink,
      meetingProvider: "zoho",
    });

    log.info("Created Zoho Meeting for skill exchange", {
      exchangeId: exchangeId.trim(),
      meetingKey,
    });

    return {
      success: true,
      reused: false,
      exchangeId: exchange.id || exchangeId.trim(),
      meetingKey,
      meetingProvider: "zoho",
      sessionType: "zoho_meet",
      role: "host",
      joinUrl: session.joinLink,
      startUrl: session.startLink || null,
    };
  }

  /**
   * Callable: Retrieves role-scoped Zoho Meeting access URL for an exchange.
   * Only `teacherId` gets `startUrl`; `requesterId` gets `joinUrl` only.
   * @param {Object} request
   * @return {Promise<Object>}
   */
  async function getZohoMeetingAccessHandler(request) {
    if (!request || !request.auth || !request.auth.uid) {
      throw new HttpsError(
          "unauthenticated",
          "Authentication required to access Zoho Meeting details.",
      );
    }

    const callerUid = request.auth.uid;
    const payload = request.data || {};
    const exchangeId = payload.exchangeId;

    const {data: exchange} = await loadExchangeOrThrow(exchangeId);

    const isTeacher = exchange.teacherId === callerUid;
    const isRequester = exchange.requesterId === callerUid;

    if (!isTeacher && !isRequester) {
      throw new HttpsError(
          "permission-denied",
          "Only exchange participants can access this meeting.",
      );
    }

    if (!exchange.zohoMeetingKey) {
      throw new HttpsError(
          "failed-precondition",
          "No Zoho Meeting is linked to this exchange.",
      );
    }

    const cfg = requireConfig();
    const meetingKey = String(exchange.zohoMeetingKey);
    const session = await fetchZohoSession(cfg, meetingKey);

    if (!session || !session.joinLink) {
      throw new HttpsError(
          "not-found",
          "Zoho Meeting session could not be found.",
      );
    }

    if (isTeacher) {
      return {
        success: true,
        exchangeId: exchange.id || exchangeId.trim(),
        meetingKey,
        meetingProvider: "zoho",
        role: "host",
        joinUrl: session.joinLink,
        startUrl: session.startLink || null,
      };
    }

    // Participant (requesterId) must never receive host startUrl
    return {
      success: true,
      exchangeId: exchange.id || exchangeId.trim(),
      meetingKey,
      meetingProvider: "zoho",
      role: "participant",
      joinUrl: session.joinLink,
    };
  }

  /**
   * Callable: Deletes a Zoho Meeting linked to an exchange.
   * Only `teacherId` can delete the meeting.
   * @param {Object} request
   * @return {Promise<Object>}
   */
  async function deleteZohoMeetingHandler(request) {
    if (!request || !request.auth || !request.auth.uid) {
      throw new HttpsError(
          "unauthenticated",
          "Authentication required to delete a Zoho Meeting.",
      );
    }

    const callerUid = request.auth.uid;
    const payload = request.data || {};
    const exchangeId = payload.exchangeId;

    const {ref, data: exchange} = await loadExchangeOrThrow(exchangeId);

    if (exchange.teacherId !== callerUid) {
      throw new HttpsError(
          "permission-denied",
          "Only the exchange teacher/mentor can delete this Zoho Meeting.",
      );
    }

    if (!exchange.zohoMeetingKey) {
      throw new HttpsError(
          "failed-precondition",
          "No Zoho Meeting is linked to this exchange.",
      );
    }

    const cfg = requireConfig();
    const meetingKey = String(exchange.zohoMeetingKey);
    const safeKey = encodeURIComponent(meetingKey);
    const delRes = await zohoMeetingRequest(
        cfg,
        "DELETE",
        `/${encodeURIComponent(cfg.zsoid)}/sessions/${safeKey}.json`,
    );

    if (delRes.status !== 204 && delRes.status !== 200 &&
        delRes.status !== 404) {
      log.error("Zoho Meeting deletion failed", {status: delRes.status});
      throw new HttpsError(
          "internal",
          "Failed to delete Zoho Meeting session.",
      );
    }

    await ref.update({
      zohoMeetingKey: null,
      meetingLink: null,
      meetingProvider: null,
      sessionType: "xchangehub",
    });

    log.info("Deleted Zoho Meeting for skill exchange", {
      exchangeId: exchangeId.trim(),
      meetingKey,
    });

    return {
      success: true,
      exchangeId: exchange.id || exchangeId.trim(),
      meetingKey,
      deleted: true,
    };
  }

  return {
    clearTokenCache,
    formatZohoStartTime,
    getAccessToken,
    createZohoMeetingHandler,
    getZohoMeetingAccessHandler,
    deleteZohoMeetingHandler,
  };
}

const defaultHandlers = createZohoMeetingHandlers();

const callableOptions = {
  secrets: [zohoClientId, zohoClientSecret, zohoRefreshToken, zohoZsoid],
};

exports.createZohoMeeting = onCall(
    callableOptions,
    defaultHandlers.createZohoMeetingHandler,
);

exports.getZohoMeetingAccess = onCall(
    callableOptions,
    defaultHandlers.getZohoMeetingAccessHandler,
);

exports.deleteZohoMeeting = onCall(
    callableOptions,
    defaultHandlers.deleteZohoMeetingHandler,
);

exports.createZohoMeetingHandlers = createZohoMeetingHandlers;
exports.formatZohoStartTime = formatZohoStartTime;
