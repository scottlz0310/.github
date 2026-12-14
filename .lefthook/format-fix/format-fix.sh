#!/bin/sh
exec sh "$(dirname "$0")/../../lint/format.sh" --write
