#!/bin/bash

COMMAND=$1
MESSAGE=$2

if [ -z "$COMMAND" ]; then
  echo "No notification command provided"
  exit 1
fi

if [ -z "$MESSAGE" ]; then
  echo "No message provided"
  exit 1
fi

# The command receives the message on stdin
printf '%s\n' "$MESSAGE" | bash -c "$COMMAND"
