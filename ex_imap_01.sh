#!/usr/bin/env bash
#
# Send email via SMTP
#
# Requires filename as argument
# Mail configuration is read from this file, see mail.config.*
#

set -o noclobber
set -o nounset
set -o pipefail

#
# Check commandline args and read configuration
#
if [ $# -ne 1 ] ; then
   echo "Usage: $0 <config-file>" >&2
   exit 1;
fi

if [ ! -f "$1" ] ; then
   echo "Could not read file $1" >&2
   exit 2;
fi

# shellcheck source=/dev/null
source "$1"


#
# Create FIFOs and connect them with SMTP-Server
#
SF="send.fifo"
RF="receive.fifo"
mkfifo {"$RF","$SF"}

case $IMAP_TYPE in
  SSL)
     tail -f "$SF" | openssl s_client -quiet -crlf -connect "${IMAP_SERVER}:${IMAP_PORT}" > "$RF" 2>/dev/null &
     ;;
  STARTTLS)
     tail -f "$SF" | openssl s_client -quiet -crlf -starttls smtp -connect "${IMAP_SERVER}:${IMAP_PORT}" > "$RF" 2>/dev/null &
     ;;
  PLAIN)
     tail -f "$SF" | nc "${IMAP_SERVER}" "${IMAP_PORT}" > "$RF" &
     ;;
  *)
     echo "Invalid IMAP_TYPE $IMAP_TYPE" >&2
     exit 1
esac


#
# Connect File Descriptor 8 with Read-FIFO
# This keeps FIFO open while one can "attach"/"detach" from file descriptor
RD=8
exec 8< "$RF"


# shellcheck disable=SC2317  # Don't warn about unreachable commands in this function
cleanup() {
   # kill nc when it still runs
   # openssl with starttls seems to shut down correctly
   # openssl with ssl has not been tested
   if ps -p $! >&/dev/null; then
      kill $!
   fi
   rm "$RF" "$SF"
}

trap cleanup EXIT

#
# Read and return one IMAP response from file descriptor $RD
#
read_answer() {
   while read -ru "$RD" line ; do
      echo "$line"
      if echo "$line" | grep -e "^$1 " > /dev/null 2>&1 ; then
         break
      fi
   done
}


#
# MAIN
#

#### LOGIN
echo "a login \"$USER\" \"${PW}\"" > "$SF"
answer_login=$(read_answer a)
if ! echo "$answer_login" | tail -1 | grep "OK " > /dev/null ; then
  echo "ERROR: login failed" >&2
  exit 1
fi

#### LIST
echo 'b list "" "*"' > "$SF"
answer_list=$(read_answer b)
echo "##### list #####"
echo "$answer_list"

#### SELECT inbox
echo 'c select inbox' > "$SF"
answer_select=$(read_answer c)
echo "##### select #####"
echo "$answer_select"

##### STATUS
echo 'd status inbox (MESSAGES)' > "$SF"
answer_status=$(read_answer d)
echo "##### status #####"
echo "$answer_status"


#### FETCH
echo 'e fetch 1:2 BODY[HEADER.FIELDS (SUBJECT)]' > "$SF"
answer_fetch=$(read_answer e)
echo "##### fetch #####"
echo "$answer_fetch"


#### LOGOUT
echo 'f logout' > "$SF"
answer_logout=$(read_answer f)
echo "##### logout #####"
echo "$answer_logout"


