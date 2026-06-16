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
# creates a somehow unique tag to be sent in request
# expect in response
create_tag() {
  uuidgen | sed 's/.*-//'
}


send_msg() {
   tag=$(create_tag)
   echo "$tag $1" > "$SF"
   read_answer "$tag"
}

#
# MAIN
#

#### LOGIN
answer_login=$(send_msg "login \"$USER\" \"${PW}\"")
if ! echo "$answer_login" | tail -1 | grep "OK " > /dev/null ; then
   echo "ERROR: login failed" >&2
   exit 1
fi

#
# get names of mailboxes
#
answer_list=$(send_msg "list \"\" \"*\"")
mailboxes=$(echo "$answer_list" | sed -n '/^* LIST /s/.*"\(.*\)./\1/p')

#
# query number of mails in all mailboxes
#
echo "Number of mails in mailboxes"
echo "----------------------------"
for i in $mailboxes ; do
   answer_status=$(send_msg "status $i (MESSAGES)")
   echo "$answer_status" | sed -n '/STATUS/s/.*STATUS \([^(]*\).MESSAGES \([0-9]\+\).*/\1\2/p'
done


# select INBOX
send_msg "select inbox" > /dev/null

# get number of messages in INBOX
number_msg=$(echo "$answer_status" | grep -i inbox | sed -e 's/[^0-9]//g')

# fetch bodystructure of all messages
answer_fetch=$(send_msg "fetch 1:$number_msg BODYSTRUCTURE")

# find mails with attachments and extract mail number and attachment name
num_and_name=$(echo  "$answer_fetch" | sed -n -e '/attachment/s/^. \([0-9][0-9]*\).*attachment" ("filename" "\([^"]*\)".*/\1\t\2/p' | sed 's/ /_/g')

count=$(echo "$num_and_name" | wc -l)

echo ""
echo "Downloading $count attachments"
echo "------------------------------"
echo "$num_and_name" | while read -r num name ; do
   echo "Mail $num: $name"
   answer_fetch=$(send_msg "fetch $num (BODY[2])")
   echo "$answer_fetch" | head -n -2 | tail -n +2 | sed -e 's/.$//' | base64 -d > "$name"
done

#### LOGOUT
answer_logout=$(send_msg "logout")
echo "$answer_logout"

exit 0

