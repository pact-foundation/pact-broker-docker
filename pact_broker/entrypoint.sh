#!/bin/sh

# PID 1 is this shell, so signals must be forwarded by hand or `docker stop`
# never reaches Puma and every shutdown ends in SIGKILL. Installed before either
# child starts, so a signal arriving during startup is forwarded rather than
# killing the shell and orphaning them.
forward_term() {
  if [ -n "${scheduler_pid:-}" ]; then
    kill -TERM "${scheduler_pid}" 2>/dev/null || true
  fi
  if [ -n "${puma_pid:-}" ]; then
    kill -TERM "${puma_pid}" 2>/dev/null || true
  fi
}
trap forward_term TERM INT

if [ "${PACT_BROKER_DATABASE_CLEAN_ENABLED}" = "true" ]; then
  bundle exec ruby /pact_broker/script/clean-scheduler.rb &
  scheduler_pid=$!
fi

bundle exec puma &
puma_pid=$!

wait "${puma_pid}"
# `wait` returns as soon as the trap fires, so wait again for the real exit.
wait "${puma_pid}"

# PID 1 exiting tears down the namespace, so the scheduler is waited on too
# or a clean in flight at shutdown is SIGKILLed mid-transaction. Waited twice
# for the same reason as Puma: a signal landing here returns the first wait.
if [ -n "${scheduler_pid:-}" ]; then
  wait "${scheduler_pid}"
  wait "${scheduler_pid}"
fi
