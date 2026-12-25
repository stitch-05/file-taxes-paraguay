#!/bin/bash

WORKING_DIR=$(dirname "$0")
CACHE_DIR=$WORKING_DIR/.cache
SCRIPT_NAME=./$(basename "$0")

ENV_FILE=$WORKING_DIR/.env
ENV_LOCAL_FILE=$WORKING_DIR/.env.local

# Load variables
[ -f $ENV_FILE ] && . $ENV_FILE
[ -f $ENV_LOCAL_FILE ] && . $ENV_LOCAL_FILE

show_usage() {
  cat << EOF
Automatically file taxes in Paraguay.
Usage: $SCRIPT_NAME [OPTIONS]

You can combine these arguments with .env and .env.local variables.

Startup:
  -h --help                               print this help information
  -u --username=USERNAME                  marangatu login username
  -p --username=PASSWORD                  marangatu login password

Notification:
  -ns --notification-service=SERVICE      Choose notification service: pushover, signal, email, command or stdout (default: none)
  -nc --notification-command=COMMAND      Command to run for the "command" service. Receives the message on stdin.
  -pt --pushover-token=TOKEN              Your application's API token. Create it at https://pushover.net
  -pu --pushover-user=USER                Your user/group key. Viewable in the Pushover's dashboard.
  -su --signal-user=USER                  Phone number of the sender. Needs signal-cli.
  -sr --signal-recipient=RECIPIENT        Phone number of the recipient. Needs signal-cli.
  -Ss --smtp-server=HOST:PORT             SMTP server and port
  -Su --smtp-user=USER                    SMTP user is usually an email address used to login to your email provider's account.
  -Sp --smtp-password=PASSWORD            SMTP password to login to your email provider's account.
  -Sr --smtp-recipient=RECIPIENT          Email address of the recipient. Separate recipient email addresses with \`;\`
  -pu --pushover-user=USER                Your user/group key. Viewable in the Pushover's dashboard.
  -mp --message-prefix=PREFIX             Prefix for notification message. Supports emojis. (default: 🇵🇾 taxes)

Wget:
  -wo --wget-output=OUTPUT                wget output for debugging (default: -q)"
  -wf --wget-flags=FLAGS                  wget flags in case you run into SSL certificate issues
                                            (default: --cipher=DEFAULT:!DH --no-check-certificate)"

Downloads:
  --ds --download-statements=BOOLEAN        Download tax statements (default: FALSE)
  --dd --download-dir=DIR                 Directory to save downloaded tax statements (default: ./downloads/)

Example:
  $SCRIPT_NAME -u USERNAME -p PASSWORD
  $SCRIPT_NAME -ns signal -su +10123456789 +19876543210
  $SCRIPT_NAME -wf "--cipher=DEFAULT:!DH --no-check-certificate"
EOF
  exit 1
}

# Handle arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    --username=*|-u=*)
      USERNAME="${1#*=}"
      shift
      ;;
    --username|-u)
      USERNAME="$2"
      shift 2
      ;;
    --password=*|-p=*)
      PASSWORD="${1#*=}"
      shift
      ;;
    --password|-p)
      PASSWORD="$2"
      shift 2
      ;;
    --notification-service=*|-ns=*)
      NOTIFICATION_SERVICE="${1#*=}"
      shift
      ;;
    --notification-service|-ns)
      NOTIFICATION_SERVICE="$2"
      shift 2
      ;;
    --notification-command=*|-nc=*)
      NOTIFICATION_COMMAND="${1#*=}"
      shift
      ;;
    --notification-command|-nc)
      NOTIFICATION_COMMAND="$2"
      shift 2
      ;;
    --pushover-token=*|-pt=*)
      PUSHOVER_TOKEN="${1#*=}"
      shift
      ;;
    --pushover-token|-pt)
      PUSHOVER_TOKEN="$2"
      shift 2
      ;;
    --pushover-user=*|-pu=*)
      PUSHOVER_USER="${1#*=}"
      shift
      ;;
    --pushover-user|-pu)
      PUSHOVER_USER="$2"
      shift 2
      ;;
    --signal-user=*|-su=*)
      SIGNAL_USER="${1#*=}"
      shift
      ;;
    --signal-user|-su)
      SIGNAL_USER="$2"
      shift 2
      ;;
    --signal-recipient=*|-sr=*)
      SIGNAL_RECIPIENT="${1#*=}"
      shift
      ;;
    --signal-recipient|-sr)
      SIGNAL_RECIPIENT="$2"
      shift 2
      ;;
    --smtp-server=*|-Ss=*)
      SMTP_SERVER="${1#*=}"
      SMTP_HOST="${SMTP_SERVER%:*}"
      SMTP_PORT="${SMTP_SERVER#*:}"
      shift
      ;;
    --smtp-server|-Ss)
      SMTP_SERVER="$2"
      SMTP_HOST="${SMTP_SERVER%:*}"
      SMTP_PORT="${SMTP_SERVER#*:}"
      shift 2
      ;;
    --smtp-user=*|-Su=*)
      SMTP_ADDR="${1#*=}"
      shift
      ;;
    --smtp-user|-Su)
      SMTP_ADDR="$2"
      shift 2
      ;;
    --smtp-password=*|-Sp=*)
      SMTP_PWD="${1#*=}"
      shift
      ;;
    --smtp-password|-Sp)
      SMTP_PWD="$2"
      shift 2
      ;;
    --smtp-recipient=*|-Sr=*)
      SMTP_RECV="${1#*=}"
      shift
      ;;
    --smtp-recipient|-Sr)
      SMTP_RECV="$2"
      shift 2
      ;;
    --message-prefix=*|-mp=*)
      MESSAGE_PREFIX="${1#*=}"
      shift
      ;;
    --message-prefix|-mp)
      MESSAGE_PREFIX="$2"
      shift 2
      ;;
    --wget-output=*|-wo=*)
      WGET_OUTPUT="${1#*=}"
      shift
      ;;
    --wget-output|-wo)
      WGET_OUTPUT="$2"
      shift 2
      ;;
    --wget-flags=*|-wf=*)
      WGET_FLAGS="${1#*=}"
      shift
      ;;
    --wget-flags|-wf)
      WGET_FLAGS="$2"
      shift 2
      ;;
    --download-statements=*|-ds=*)
      DOWNLOAD_STATEMENTS="${1#*=}"
      shift
      ;;
    --download-statements|-ds)
      DOWNLOAD_STATEMENTS="$2"
      shift 2
      ;;
    --download-dir=*|-dd=*)
      DOWNLOAD_DIR="${1#*=}"
      shift
      ;;
    --download-dir|-dd)
      DOWNLOAD_DIR="$2"
      shift 2
      ;;
    --help|-h)
      show_usage
      shift
      ;;
    *)
      echo "Unknown argument $1"
      shift
      exit 1
      ;;
  esac
done

. $WORKING_DIR/migrations
. $WORKING_DIR/functions

# Create logs folder if debug mode is enabled
if is_debug; then
  mkdir -p "$WORKING_DIR/logs"
fi

if [[ ! "$USERNAME" || ! "$PASSWORD"  ]]; then
  echo -e "Please set login credentials in .env, .env.local, or as script arguments.\nSee $SCRIPT_NAME --help"
  exit 1
fi

# Make sure to install wget
if ! is_required wget; then
  install_instructions wget
fi

# Make sure to install jq
if ! is_required jq; then
  install_instructions jq
fi

# Make sure to install xmllint
if ! is_required xmllint; then
  install_instructions xmllint libxml2-utils libxml2
fi

COOKIES_FILE=$WORKING_DIR/cookies.txt

URL_HOST="https://marangatu.set.gov.py"
URL_BASE="$URL_HOST/eset"

METHOD_AUTH="authenticate"
METHOD_PROFILE="perfil/publico"
METHOD_PENDING="perfil/vencimientos"
METHOD_MENU="perfil/menu"
METHOD_CHECK_PROFILE="perfil/informacionControlesPerfil"
METHOD_DECLARATION="perfil/declaracion"

# Load random user agent
UA_FILE=$WORKING_DIR/user-agents.txt
RAND=$(od -d -N2 -An /dev/urandom)
LINES=$(cat $UA_FILE | wc -l)
LINE=$(( RAND % LINES + 1 ))
UA=$(head -$LINE $UA_FILE | tail -1)

echo "Checking session..."

HOME_PAGE=$(send_request "$URL_BASE")

if echo $HOME_PAGE | grep -q "/eset/logout"; then
  echo "Logged in"
else
  echo "Logging in..."

  random_sleep
  LOGIN=$(send_request_login --post-data "usuario=$USERNAME&clave=$PASSWORD" "$URL_BASE/$METHOD_AUTH")

  if echo $LOGIN | grep -q "Usuario o Contraseña incorrectos"; then
    send_message "Error" "Incorrect login credentials"
    exit 1
  elif echo $LOGIN | grep -q "Código de Seguridad no es correcto"; then
    send_message "Error" "Login on the website and fill out a captcha first https://marangatu.set.gov.py/eset/login?login_error=2&usuario=$USERNAME"
    exit 1
  else
    echo "Logged in"
  fi
fi

TOKEN=$(encrypt {})
TOKEN=$(urlencode $TOKEN)

random_sleep
PROFILE=$(send_request "$URL_BASE/$METHOD_PROFILE?t3=$TOKEN")

CEDULA=$(echo $PROFILE | jq --raw-output '.rucActivo' 2>/dev/null)
DV=$(echo $PROFILE | jq --raw-output '.dvActivo' 2>/dev/null)
NAME=$(echo $PROFILE | jq --raw-output '.nombre' 2>/dev/null)

if [[ ! "$NAME" = "" ]]; then
  echo "Welcome $(echo $NAME | awk '{print $2}')!"
else
  send_message "Error" "Could not get user data"
  exit 1
fi

# Check profile info
echo "Checking profile info changes..."

random_sleep
CHECK_PROFILE=$(send_request "$URL_BASE/$METHOD_CHECK_PROFILE?t3=$TOKEN")

MUST_UPDATE=$(echo "${CHECK_PROFILE}" | jq --raw-output '.debeActualizar' 2>/dev/null)

if [[ "$MUST_UPDATE" == "true" ]]; then
  for row in $(echo "${CHECK_PROFILE}" | jq -r '.vinculos[] | @base64'); do
    NAME=$(decode_jq '.texto')
    NAME_SAFE=$(echo "$NAME" | tr ' ' '_' | tr '[:upper:]' '[:lower:]')
    LINK=$(decode_jq '.url')

    echo "================"
    echo "Profile data $NAME must be updated"

    if [ -f $WORKING_DIR/forms/$NAME_SAFE ]; then
      . $WORKING_DIR/forms/$NAME_SAFE $LINK
    else
      ERROR="Profile data $NAME requested but not yet implemented. Please update it manually."

      send_message "Error" "$ERROR"
    fi
  done
else
  echo "No pending profile actions"
fi

CURRENT_PERIOD=$(period)

# See if there's any pending forms
echo "Checking pending forms..."

random_sleep
PENDING=$(send_request "$URL_BASE/$METHOD_PENDING?t3=$TOKEN")

PENDING_ACTIONS=$(echo "${PENDING}" | jq -r '.[] | @base64')

if [[ ! "$PENDING_ACTIONS" = "" ]]; then
  # Get the current list of menu items
  echo "Fetching menu items..."

  random_sleep
  MENU=$(send_request "$URL_BASE/$METHOD_MENU?t3=$TOKEN")

  # Fill out a pending form
  for row in $(echo "${PENDING}" | jq -r '.[] | @base64'); do
    TAX=$(decode_jq '.impuesto')
    REQUESTED_PERIOD=$(decode_jq '.periodo')

    echo "================"
    echo "Tax form no. $TAX needs to be filed"
    if [ -f $WORKING_DIR/forms/$TAX ]; then
      if [[ "$REQUESTED_PERIOD" = "$CURRENT_PERIOD" ]]; then
        [ -f $WORKING_DIR/forms/$TAX ] && . $WORKING_DIR/forms/$TAX $REQUESTED_PERIOD
      else
        echo "Please wait for the next fiscal period (e.g. next month) to begin."
      fi
    else
      ERROR="Tax form no. $TAX requested but not yet implemented. Please file it manually."

      send_message "Error" "$ERROR"
    fi
  done
else
  echo "No pending actions"
fi

if [ "$DOWNLOAD_STATEMENTS" = "TRUE" ]; then
  if [ "$DOWNLOAD_DIR" = "" ]; then
    DOWNLOAD_DIR="$WORKING_DIR/downloads"
  fi

  echo "Downloading tax statements..."
  random_sleep
  DECLARATION=$(send_request "$URL_BASE/$METHOD_DECLARATION?t3=$TOKEN")

  DECLARATION_ACTIONS=$(echo "${DECLARATION}" | jq -r '.[] | @base64')

  if [[ ! "$DECLARATION_ACTIONS" = "" ]]; then
    # Create downloads directory
    [[ ! -d "$DOWNLOAD_DIR" ]] && mkdir -p "$DOWNLOAD_DIR"

    # Download statements
    for row in $(echo $DECLARATION_ACTIONS); do
      DOCUMENT=$(decode_jq '.numeroDocumento')
      PERIOD=$(decode_jq '.periodo')
      URL=$(decode_jq '.urlConsulta')
      STATEMENT_NAME=${PERIOD}_$DOCUMENT.html

      # Download only if not yet downloaded
      if [[ ! -f "$DOWNLOAD_DIR/$STATEMENT_NAME" ]]; then
        download_statement $URL $STATEMENT_NAME
      else
        echo "Document no. $DOCUMENT for period $PERIOD already downloaded"
      fi
    done
  else
    echo "No tax statements available for download"
  fi
fi

exit 0
