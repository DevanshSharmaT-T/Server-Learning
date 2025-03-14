# Resources

## Official

- Documentation: <https://redis.io/docs/latest/>
- Command reference (every command, its complexity and ACL categories): <https://redis.io/docs/latest/commands/>
- Data types: <https://redis.io/docs/latest/develop/data-types/>
- Streams: <https://redis.io/docs/latest/develop/data-types/streams/>
- Persistence (RDB and AOF): <https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/>
- Eviction policies: <https://redis.io/docs/latest/develop/reference/eviction/>
- ACL: <https://redis.io/docs/latest/operate/oss_and_stack/management/security/acl/>
- Security overview: <https://redis.io/docs/latest/operate/oss_and_stack/management/security/>
- Replication: <https://redis.io/docs/latest/operate/oss_and_stack/management/replication/>
- Sentinel: <https://redis.io/docs/latest/operate/oss_and_stack/management/sentinel/>
- Cluster tutorial (scaling): <https://redis.io/docs/latest/operate/oss_and_stack/management/scaling/>
- Cluster specification: <https://redis.io/docs/latest/operate/oss_and_stack/reference/cluster-spec/>
- Self-documented `redis.conf` (every directive explained): <https://github.com/redis/redis/blob/unstable/redis.conf>
- Self-documented `sentinel.conf`: <https://github.com/redis/redis/blob/unstable/sentinel.conf>
- Source: <https://github.com/redis/redis>
- Docker image: <https://hub.docker.com/_/redis>

The redis.io docs are reorganized from time to time. If a deep link moves, search from the documentation home.

## Deep dives

- Latency diagnosis: <https://redis.io/docs/latest/operate/oss_and_stack/management/optimization/latency/>
- Memory optimization: <https://redis.io/docs/latest/operate/oss_and_stack/management/optimization/memory-optimization/>
- Redis protocol (RESP): <https://redis.io/docs/latest/develop/reference/protocol-spec/>
- Martin Kleppmann, "How to do distributed locking" (why Redis locks need care): <https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html>

## Valkey (open-source fork)

- Website and docs: <https://valkey.io/>
- Source: <https://github.com/valkey-io/valkey>
- Docker image: <https://hub.docker.com/r/valkey/valkey>

## Clients and tools

- redis-py (Python client used in this repo): <https://github.com/redis/redis-py> · docs <https://redis.readthedocs.io/>
- Redis Insight (desktop GUI: browse keys, profiler, memory analysis): <https://redis.io/insight/>
- Redis University (free courses): <https://university.redis.io/>

## Books

- Josiah L. Carlson, *Redis in Action* (Manning, 2013). Older version of Redis, but the data-modeling chapters are still the best introduction to thinking in Redis types.
- Martin Kleppmann, *Designing Data-Intensive Applications* (O'Reilly). Not about Redis, but the chapters on replication and partitioning explain what Sentinel and Cluster trade off.
