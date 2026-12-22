const {describe, it} = require("node:test");
const assert = require("node:assert/strict");

const {
  createZohoMeetingHandlers,
  formatZohoStartTime,
} = require("../zoho_meeting");

const TEST_SECRETS = {
  clientId: "dummy_client_id_001",
  clientSecret: "dummy_client_secret_002",
  refreshToken: "dummy_refresh_token_003",
  zsoid: "60097623250",
  xZsource: "XChangeHub",
  accountsDomain: "accounts.zoho.in",
  meetingDomain: "meeting.zoho.in",
};

const SAMPLE_START_LINK = "https://meeting.zoho.in/meeting-start?key=host_secret_123";
const SAMPLE_JOIN_LINK = "https://meeting.zoho.in/join?key=9988776655";
const SAMPLE_ACCESS_TOKEN = "1000.mock_access_token_xyz";
const SAMPLE_ACCESS_TOKEN_2 = "1000.mock_access_token_refreshed";

/**
 * Creates an in-memory mock Firestore DB for skill_exchanges.
 * @param {Object} initialExchanges
 * @return {Object}
 */
function createMockDb(initialExchanges) {
  const store = {};
  const keys = Object.keys(initialExchanges || {});
  for (let i = 0; i < keys.length; i++) {
    const id = keys[i];
    store[id] = Object.assign({}, initialExchanges[id]);
  }

  return {
    store,
    collection(name) {
      assert.equal(name, "skill_exchanges");
      return {
        doc(id) {
          return {
            async get() {
              if (!Object.prototype.hasOwnProperty.call(store, id)) {
                return {exists: false, data: () => undefined};
              }
              return {
                exists: true,
                data: () => Object.assign({}, store[id]),
              };
            },
            async update(fields) {
              if (!Object.prototype.hasOwnProperty.call(store, id)) {
                throw new Error("Document does not exist");
              }
              Object.assign(store[id], fields);
            },
          };
        },
      };
    },
  };
}

/**
 * Builds a Response-like mock object for fetchImpl.
 * @param {number} status
 * @param {Object|null} jsonObj
 * @return {Object}
 */
function mockResponse(status, jsonObj) {
  return {
    status,
    ok: status >= 200 && status < 300,
    async text() {
      if (jsonObj === null || jsonObj === undefined) {
        return "";
      }
      return JSON.stringify(jsonObj);
    },
  };
}

/**
 * Captures logs to verify secrets and meeting URLs are never logged.
 * @return {Object}
 */
function createSpyLogger() {
  const entries = [];
  return {
    entries,
    info(msg, meta) {
      entries.push({level: "info", msg, meta});
    },
    warn(msg, meta) {
      entries.push({level: "warn", msg, meta});
    },
    error(msg, meta) {
      entries.push({level: "error", msg, meta});
    },
  };
}

/**
 * Verifies no sensitive strings appear anywhere in captured logs.
 * @param {Array} entries
 */
function assertNoSecretsInLogs(entries) {
  const serialized = JSON.stringify(entries);
  const sensitiveValues = [
    TEST_SECRETS.clientId,
    TEST_SECRETS.clientSecret,
    TEST_SECRETS.refreshToken,
    SAMPLE_ACCESS_TOKEN,
    SAMPLE_ACCESS_TOKEN_2,
    SAMPLE_START_LINK,
    SAMPLE_JOIN_LINK,
  ];
  for (let i = 0; i < sensitiveValues.length; i++) {
    assert.equal(
        serialized.includes(sensitiveValues[i]),
        false,
        "Log output must never expose secrets or meeting URLs",
    );
  }
}

describe("Zoho Meeting Backend Service", () => {
  it("formats startTime into Zoho MMM dd, yyyy hh:mm a in Asia/Kolkata", () => {
    const formatted = formatZohoStartTime(
        "2026-12-15T14:30:00.000Z",
        "Asia/Kolkata",
    );
    assert.equal(formatted, "Dec 15, 2026 08:00 PM");
  });

  it("caches OAuth access token and refreshes on expiry", async () => {
    let currentTimeMs = 1700000000000;
    let tokenCalls = 0;

    const fetchImpl = async (url) => {
      assert.equal(url, "https://accounts.zoho.in/oauth/v2/token");
      tokenCalls++;
      return mockResponse(200, {
        access_token: tokenCalls === 1 ?
          SAMPLE_ACCESS_TOKEN :
          SAMPLE_ACCESS_TOKEN_2,
        expires_in: 3600,
      });
    };

    const log = createSpyLogger();
    const svc = createZohoMeetingHandlers({
      getConfig: () => TEST_SECRETS,
      fetchImpl,
      logger: log,
      now: () => currentTimeMs,
      retryDelayMs: 0,
    });

    const t1 = await svc.getAccessToken(TEST_SECRETS);
    const t2 = await svc.getAccessToken(TEST_SECRETS);
    assert.equal(t1, SAMPLE_ACCESS_TOKEN);
    assert.equal(t2, SAMPLE_ACCESS_TOKEN);
    assert.equal(tokenCalls, 1);

    // Advance past (3600 - 60)s buffer -> triggers refresh
    currentTimeMs += 3550 * 1000;
    const t3 = await svc.getAccessToken(TEST_SECRETS);
    assert.equal(t3, SAMPLE_ACCESS_TOKEN_2);
    assert.equal(tokenCalls, 2);
    assertNoSecretsInLogs(log.entries);
  });

  it("deduplicates concurrent token refresh requests", async () => {
    let tokenCalls = 0;
    const fetchImpl = async () => {
      tokenCalls++;
      await new Promise((r) => setTimeout(r, 15));
      return mockResponse(200, {
        access_token: SAMPLE_ACCESS_TOKEN,
        expires_in: 3600,
      });
    };

    const svc = createZohoMeetingHandlers({
      getConfig: () => TEST_SECRETS,
      fetchImpl,
      logger: createSpyLogger(),
      retryDelayMs: 0,
    });

    const results = await Promise.all([
      svc.getAccessToken(TEST_SECRETS),
      svc.getAccessToken(TEST_SECRETS),
      svc.getAccessToken(TEST_SECRETS),
    ]);
    assert.deepEqual(results, [
      SAMPLE_ACCESS_TOKEN,
      SAMPLE_ACCESS_TOKEN,
      SAMPLE_ACCESS_TOKEN,
    ]);
    assert.equal(tokenCalls, 1);
  });

  it("creates Zoho Meeting for teacher and stores only joinLink", async () => {
    const db = createMockDb({
      ex_1: {
        id: "ex_1",
        teacherId: "teacher_uid",
        requesterId: "learner_uid",
        teacherName: "Alice",
        requesterName: "Bob",
        skillRequested: "Flutter WebRTC",
        status: "accepted",
        scheduledTime: "2026-12-20T10:00:00.000Z",
        duration: 45,
      },
    });

    const requests = [];
    const fetchImpl = async (url, init) => {
      requests.push({url, method: init.method, headers: init.headers,
        body: init.body});
      if (url.endsWith("/oauth/v2/token")) {
        return mockResponse(200, {
          access_token: SAMPLE_ACCESS_TOKEN,
          expires_in: 3600,
        });
      }
      if (url === "https://meeting.zoho.in/api/v2/user.json") {
        return mockResponse(200, {
          userDetails: {
            zsoid: 60097623250,
            zuid: 60097620957,
            redirectionServer: "meeting.zoho.in",
          },
        });
      }
      if (url === "https://meeting.zoho.in/api/v2/60097623250/sessions.json") {
        const parsed = JSON.parse(init.body);
        assert.equal(parsed.session.presenter, "60097620957");
        assert.equal(parsed.session.duration, 45 * 60 * 1000);
        assert.equal(parsed.session.timezone, "Asia/Kolkata");
        assert.equal(parsed.session.startTime, "Dec 20, 2026 03:30 PM");
        return mockResponse(201, {
          session: {
            meetingKey: 9988776655,
            joinLink: SAMPLE_JOIN_LINK,
            startLink: SAMPLE_START_LINK,
          },
        });
      }
      throw new Error(`Unexpected URL: ${url}`);
    };

    const log = createSpyLogger();
    const svc = createZohoMeetingHandlers({
      getDb: () => db,
      getConfig: () => TEST_SECRETS,
      fetchImpl,
      logger: log,
      retryDelayMs: 0,
    });

    const res = await svc.createZohoMeetingHandler({
      auth: {uid: "teacher_uid"},
      data: {exchangeId: "ex_1"},
    });

    assert.equal(res.success, true);
    assert.equal(res.reused, false);
    assert.equal(res.role, "host");
    assert.equal(res.meetingKey, "9988776655");
    assert.equal(res.joinUrl, SAMPLE_JOIN_LINK);
    assert.equal(res.startUrl, SAMPLE_START_LINK);

    // Verify required headers on Zoho Meeting calls
    const createCall = requests[2];
    assert.equal(
        createCall.headers.Authorization,
        `Zoho-oauthtoken ${SAMPLE_ACCESS_TOKEN}`,
    );
    assert.equal(createCall.headers["X-ZSOURCE"], "XChangeHub");

    // Verify Firestore stores ONLY non-sensitive metadata and NO startLink
    assert.equal(db.store.ex_1.sessionType, "zoho_meet");
    assert.equal(db.store.ex_1.zohoMeetingKey, "9988776655");
    assert.equal(db.store.ex_1.meetingLink, SAMPLE_JOIN_LINK);
    assert.equal(db.store.ex_1.meetingProvider, "zoho");
    assert.equal(db.store.ex_1.startLink, undefined);
    assert.equal(db.store.ex_1.startUrl, undefined);
    assertNoSecretsInLogs(log.entries);
  });

  it("enforces role-scoped access for teacher vs learner", async () => {
    const db = createMockDb({
      ex_2: {
        id: "ex_2",
        teacherId: "teacher_uid",
        requesterId: "learner_uid",
        zohoMeetingKey: "9988776655",
      },
    });

    const fetchImpl = async (url) => {
      if (url.endsWith("/oauth/v2/token")) {
        return mockResponse(200, {
          access_token: SAMPLE_ACCESS_TOKEN,
          expires_in: 3600,
        });
      }
      if (url.endsWith("/60097623250/sessions/9988776655.json")) {
        return mockResponse(200, {
          session: {
            meetingKey: 9988776655,
            joinLink: SAMPLE_JOIN_LINK,
            startLink: SAMPLE_START_LINK,
          },
        });
      }
      throw new Error(`Unexpected URL: ${url}`);
    };

    const log = createSpyLogger();
    const svc = createZohoMeetingHandlers({
      getDb: () => db,
      getConfig: () => TEST_SECRETS,
      fetchImpl,
      logger: log,
      retryDelayMs: 0,
    });

    const hostAccess = await svc.getZohoMeetingAccessHandler({
      auth: {uid: "teacher_uid"},
      data: {exchangeId: "ex_2"},
    });
    assert.equal(hostAccess.role, "host");
    assert.equal(hostAccess.startUrl, SAMPLE_START_LINK);
    assert.equal(hostAccess.joinUrl, SAMPLE_JOIN_LINK);

    const learnerAccess = await svc.getZohoMeetingAccessHandler({
      auth: {uid: "learner_uid"},
      data: {exchangeId: "ex_2"},
    });
    assert.equal(learnerAccess.role, "participant");
    assert.equal(learnerAccess.joinUrl, SAMPLE_JOIN_LINK);
    assert.equal(Object.prototype.hasOwnProperty.call(
        learnerAccess,
        "startUrl",
    ), false);
    assertNoSecretsInLogs(log.entries);
  });

  it("rejects unauthenticated, unauthorized, and non-teacher mutations",
      async () => {
        const db = createMockDb({
          ex_3: {
            id: "ex_3",
            teacherId: "teacher_uid",
            requesterId: "learner_uid",
            zohoMeetingKey: "9988776655",
            status: "accepted",
          },
        });

        const svc = createZohoMeetingHandlers({
          getDb: () => db,
          getConfig: () => TEST_SECRETS,
          fetchImpl: async () => {
            throw new Error("Should not hit Zoho API on auth failure");
          },
          logger: createSpyLogger(),
          retryDelayMs: 0,
        });

        await assert.rejects(
            () => svc.createZohoMeetingHandler({auth: null, data: {
              exchangeId: "ex_3",
            }}),
            {code: "unauthenticated"},
        );
        await assert.rejects(
            () => svc.getZohoMeetingAccessHandler({auth: null, data: {
              exchangeId: "ex_3",
            }}),
            {code: "unauthenticated"},
        );
        await assert.rejects(
            () => svc.deleteZohoMeetingHandler({auth: null, data: {
              exchangeId: "ex_3",
            }}),
            {code: "unauthenticated"},
        );

        // Learner cannot create or delete
        await assert.rejects(
            () => svc.createZohoMeetingHandler({
              auth: {uid: "learner_uid"},
              data: {exchangeId: "ex_3"},
            }),
            {code: "permission-denied"},
        );
        await assert.rejects(
            () => svc.deleteZohoMeetingHandler({
              auth: {uid: "learner_uid"},
              data: {exchangeId: "ex_3"},
            }),
            {code: "permission-denied"},
        );

        // Non-participant stranger cannot access or delete
        await assert.rejects(
            () => svc.getZohoMeetingAccessHandler({
              auth: {uid: "stranger_uid"},
              data: {exchangeId: "ex_3"},
            }),
            {code: "permission-denied"},
        );
        await assert.rejects(
            () => svc.deleteZohoMeetingHandler({
              auth: {uid: "stranger_uid"},
              data: {exchangeId: "ex_3"},
            }),
            {code: "permission-denied"},
        );
      });

  it("rejects missing, malformed, or nonexistent exchange IDs", async () => {
    const db = createMockDb({
      ex_no_meeting: {
        id: "ex_no_meeting",
        teacherId: "teacher_uid",
        requesterId: "learner_uid",
      },
    });

    const svc = createZohoMeetingHandlers({
      getDb: () => db,
      getConfig: () => TEST_SECRETS,
      fetchImpl: async () => mockResponse(200, {}),
      logger: createSpyLogger(),
      retryDelayMs: 0,
    });

    await assert.rejects(
        () => svc.createZohoMeetingHandler({
          auth: {uid: "teacher_uid"},
          data: {},
        }),
        {code: "invalid-argument"},
    );
    await assert.rejects(
        () => svc.getZohoMeetingAccessHandler({
          auth: {uid: "teacher_uid"},
          data: {exchangeId: "bad/id"},
        }),
        {code: "invalid-argument"},
    );
    await assert.rejects(
        () => svc.createZohoMeetingHandler({
          auth: {uid: "teacher_uid"},
          data: {exchangeId: "does_not_exist"},
        }),
        {code: "not-found"},
    );
    await assert.rejects(
        () => svc.getZohoMeetingAccessHandler({
          auth: {uid: "teacher_uid"},
          data: {exchangeId: "ex_no_meeting"},
        }),
        {code: "failed-precondition"},
    );
    await assert.rejects(
        () => svc.deleteZohoMeetingHandler({
          auth: {uid: "teacher_uid"},
          data: {exchangeId: "ex_no_meeting"},
        }),
        {code: "failed-precondition"},
    );
  });

  it("allows teacher to delete meeting and resets exchange fields",
      async () => {
        const db = createMockDb({
          ex_del: {
            id: "ex_del",
            teacherId: "teacher_uid",
            requesterId: "learner_uid",
            sessionType: "zoho_meet",
            zohoMeetingKey: "9988776655",
            meetingLink: SAMPLE_JOIN_LINK,
            meetingProvider: "zoho",
          },
        });

        let deletedUrl = null;
        const fetchImpl = async (url, init) => {
          if (url.endsWith("/oauth/v2/token")) {
            return mockResponse(200, {
              access_token: SAMPLE_ACCESS_TOKEN,
              expires_in: 3600,
            });
          }
          if (init.method === "DELETE") {
            deletedUrl = url;
            return mockResponse(204, null);
          }
          throw new Error(`Unexpected call: ${init.method} ${url}`);
        };

        const svc = createZohoMeetingHandlers({
          getDb: () => db,
          getConfig: () => TEST_SECRETS,
          fetchImpl,
          logger: createSpyLogger(),
          retryDelayMs: 0,
        });

        const res = await svc.deleteZohoMeetingHandler({
          auth: {uid: "teacher_uid"},
          data: {exchangeId: "ex_del"},
        });

        assert.equal(res.deleted, true);
        assert.equal(
            deletedUrl,
            "https://meeting.zoho.in/api/v2/60097623250/sessions/9988776655.json",
        );
        assert.equal(db.store.ex_del.zohoMeetingKey, null);
        assert.equal(db.store.ex_del.meetingLink, null);
        assert.equal(db.store.ex_del.meetingProvider, null);
        assert.equal(db.store.ex_del.sessionType, "xchangehub");
      });

  it("retries on 401 token expiry and 5xx idempotent failures", async () => {
    const db = createMockDb({
      ex_retry: {
        id: "ex_retry",
        teacherId: "teacher_uid",
        requesterId: "learner_uid",
        zohoMeetingKey: "9988776655",
      },
    });

    let tokenCalls = 0;
    let getCalls = 0;

    const fetchImpl = async (url) => {
      if (url.endsWith("/oauth/v2/token")) {
        tokenCalls++;
        if (tokenCalls === 1) {
          // Transient 500 on first refresh attempt -> retries
          return mockResponse(500, {error: "server_error"});
        }
        return mockResponse(200, {
          access_token: tokenCalls === 2 ?
            SAMPLE_ACCESS_TOKEN :
            SAMPLE_ACCESS_TOKEN_2,
          expires_in: 3600,
        });
      }
      if (url.endsWith("/60097623250/sessions/9988776655.json")) {
        getCalls++;
        if (getCalls === 1) {
          // Simulate expired/revoked token -> triggers cache clear & re-refresh
          return mockResponse(401, {error: "invalid_token"});
        }
        if (getCalls === 2) {
          // Simulate transient 502 on GET -> retries idempotently
          return mockResponse(502, {error: "bad_gateway"});
        }
        return mockResponse(200, {
          session: {
            meetingKey: 9988776655,
            joinLink: SAMPLE_JOIN_LINK,
            startLink: SAMPLE_START_LINK,
          },
        });
      }
      throw new Error(`Unexpected URL: ${url}`);
    };

    const log = createSpyLogger();
    const svc = createZohoMeetingHandlers({
      getDb: () => db,
      getConfig: () => TEST_SECRETS,
      fetchImpl,
      logger: log,
      retryDelayMs: 0,
    });

    const access = await svc.getZohoMeetingAccessHandler({
      auth: {uid: "learner_uid"},
      data: {exchangeId: "ex_retry"},
    });

    assert.equal(access.joinUrl, SAMPLE_JOIN_LINK);
    assert.equal(tokenCalls, 3);
    assert.equal(getCalls, 3);
    assertNoSecretsInLogs(log.entries);
  });

  it("handles permanent Zoho API errors cleanly without exposing secrets",
      async () => {
        const db = createMockDb({
          ex_fail: {
            id: "ex_fail",
            teacherId: "teacher_uid",
            requesterId: "learner_uid",
            status: "accepted",
          },
        });

        const log = createSpyLogger();
        const svc = createZohoMeetingHandlers({
          getDb: () => db,
          getConfig: () => TEST_SECRETS,
          fetchImpl: async () => mockResponse(400, {error: "invalid_client"}),
          logger: log,
          retryDelayMs: 0,
        });

        await assert.rejects(
            () => svc.createZohoMeetingHandler({
              auth: {uid: "teacher_uid"},
              data: {exchangeId: "ex_fail"},
            }),
            {code: "internal"},
        );
        assertNoSecretsInLogs(log.entries);
      });
});
