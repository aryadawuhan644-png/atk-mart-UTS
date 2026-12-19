<?php

namespace App\Services\RabbitMQ;

use Closure;
use PhpAmqpLib\Channel\AMQPChannel;
use PhpAmqpLib\Connection\AbstractConnection;
use PhpAmqpLib\Connection\AMQPStreamConnection;
use PhpAmqpLib\Wire\AMQPTable;
use Throwable;

class RabbitMQTopologyService
{
    /** @var array<string, mixed> */
    private array $config;

    /** @var Closure(): AbstractConnection */
    private Closure $connectionFactory;

    /**
     * @param array<string, mixed>|null $config
     * @param (Closure(): AbstractConnection)|null $connectionFactory
     */
    public function __construct(?array $config = null, ?Closure $connectionFactory = null)
    {
        $this->config = $config ?? (array) config('rabbitmq', []);
        $this->connectionFactory = $connectionFactory ?? fn (): AbstractConnection => new AMQPStreamConnection(
            (string) ($this->config['host'] ?? '127.0.0.1'),
            (int) ($this->config['port'] ?? 5672),
            (string) ($this->config['user'] ?? 'atk_mart_app'),
            (string) ($this->config['password'] ?? ''),
            (string) ($this->config['vhost'] ?? '/atk-mart'),
            false,
            'AMQPLAIN',
            null,
            'en_US',
            (float) ($this->config['connection_timeout'] ?? 5.0),
            (float) ($this->config['read_write_timeout'] ?? 10.0),
            null,
            false,
            (int) ($this->config['heartbeat'] ?? 30)
        );
    }

    /**
     * Deklarasi idempotent seluruh exchange, queue, retry queue (TTL), DLQ, dan binding di vhost /atk-mart.
     */
    public function declareTopology(): void
    {
        $connection = null;
        $channel = null;

        try {
            $connection = ($this->connectionFactory)();
            $channel = $connection->channel();
            $this->declareOnChannel($channel);
        } finally {
            if ($channel !== null) {
                try {
                    $channel->close();
                } catch (Throwable) {
                }
            }
            if ($connection !== null) {
                try {
                    $connection->close();
                } catch (Throwable) {
                }
            }
        }
    }

    public function declareOnChannel(AMQPChannel $channel): void
    {
        $eventsExchange = (string) ($this->config['exchange'] ?? 'atk_mart.events');
        $eventsType = (string) ($this->config['exchange_type'] ?? 'topic');
        $dlxExchange = (string) ($this->config['dlx_exchange'] ?? 'atk_mart.dlx');
        $retryTtlMs = (int) ($this->config['retry_ttl_ms'] ?? 10000);
        $queues = (array) ($this->config['queues'] ?? []);

        // 1. Exchange utama (topic, durable) & DLX (direct, durable)
        $channel->exchange_declare($eventsExchange, $eventsType, false, true, false);
        $channel->exchange_declare($dlxExchange, 'direct', false, true, false);

        // 2. Deklarasi setiap queue utama + retry queue (TTL) + DLQ + bindings
        foreach ($queues as $consumerKey => $qCfg) {
            $mainQueue = (string) ($qCfg['name'] ?? "atk_mart.{$consumerKey}");
            $retryQueue = (string) ($qCfg['retry_queue'] ?? "{$mainQueue}.retry");
            $dlq = (string) ($qCfg['dlq'] ?? "{$mainQueue}.dlq");
            $bindingKey = (string) ($qCfg['binding_key'] ?? 'atk_mart.#');
            $requeueKey = "{$mainQueue}.requeue";

            // Main queue (durable) -> bound to atk_mart.events (Pub/Sub) & DLX requeue
            $channel->queue_declare($mainQueue, false, true, false, false);
            $channel->queue_bind($mainQueue, $eventsExchange, $bindingKey);
            $channel->queue_bind($mainQueue, $dlxExchange, $requeueKey);

            // Retry queue (durable + TTL -> dead-letter balik ke main queue masing-masing)
            $retryArgs = new AMQPTable([
                'x-message-ttl' => $retryTtlMs,
                'x-dead-letter-exchange' => $dlxExchange,
                'x-dead-letter-routing-key' => $requeueKey,
            ]);
            $channel->queue_declare($retryQueue, false, true, false, false, false, $retryArgs);
            $channel->queue_bind($retryQueue, $dlxExchange, $retryQueue);

            // Dead Letter Queue (durable)
            $channel->queue_declare($dlq, false, true, false, false);
            $channel->queue_bind($dlq, $dlxExchange, $dlq);
        }
    }
}
