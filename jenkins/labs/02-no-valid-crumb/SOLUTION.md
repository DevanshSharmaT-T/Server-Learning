# Solution — Lab 02

## Root cause

Without `-f`, the POST shows the real error:

```
HTTP ERROR 403 No valid crumb was included in the request
```

The script does fetch a crumb and send it in the `Jenkins-Crumb` header. But a crumb is not valid on its own. Jenkins computes it from the user **and the web session**: since Jenkins 2.176.2 the crumb is bound to the session that requested it. The crumb request's response sets a session cookie:

```
Set-Cookie: JSESSIONID.1a2b3c4d=node0abc...; Path=/; HttpOnly
```

`trigger.sh` makes two separate `curl` calls and does not keep cookies, so the POST arrives in a **new** session, and the crumb from the old session does not match. Older Jenkins versions accepted that, which is why the script "worked for years".

## Fix

### Option A: keep the session cookie

```diff
+JAR=$(mktemp)
+trap 'rm -f "$JAR"' EXIT
+
 CRUMB=$(curl -fsS -u "$JENKINS_USER:$JENKINS_PASSWORD" \
+  -c "$JAR" \
   "$JENKINS_URL/crumbIssuer/api/json" \
   | sed -n 's/.*"crumb":"\([^"]*\)".*/\1/p')

 curl -fsS -u "$JENKINS_USER:$JENKINS_PASSWORD" \
+  -b "$JAR" \
   -H "Jenkins-Crumb: $CRUMB" \
   -X POST "$JENKINS_URL/job/release/build"
```

`-c` writes the cookies of the first response to a file, `-b` sends them with the second request. Same session, valid crumb.

### Option B (better for automation): an API token, no crumb

1. Log in as `admin`, click the user name (top right) > **Security** > **API Token** > **Add new Token**, name it `release-script`, **Generate**, copy the value (shown only once).
2. Simplify the script:

```bash
JENKINS_TOKEN=${JENKINS_TOKEN:?set JENKINS_TOKEN to an API token}

curl -fsS -u "$JENKINS_USER:$JENKINS_TOKEN" \
  -X POST "$JENKINS_URL/job/release/build"
```

```sh
JENKINS_TOKEN=11a2b3c4... ./trigger.sh
```

For `./verify.sh`, which runs `./trigger.sh` without extra variables, keep the token in an environment variable that your shell exports, or (lab only) as the default in the script.

Requests authenticated with an API token are **exempt** from CSRF protection: CSRF attacks ride on a browser's session cookie, and a token is never sent automatically by a browser.

```sh
./verify.sh
```

## Lesson

- `403 No valid crumb` with a crumb in the request almost always means a **missing or different session cookie**. Behind a load balancer it can also mean the two requests reached different controllers or that a proxy strips cookies.
- **Scripts should use API tokens**, not passwords: no crumb dance, revocable one at a time, and Jenkins shows when each token was last used. Create a dedicated user for automation (for example `release-bot`) with only the permissions it needs.
- **Never disable CSRF protection** to make a script work. It protects every logged-in user's browser from pages that submit forms to Jenkins on their behalf.
