#!/bin/bash
here=$(cd "$(dirname "$0")" && pwd)
exec "$here/../_fixture/make-repo.sh" "$here"
