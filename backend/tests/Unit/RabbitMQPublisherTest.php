<?php

namespace Tests\Unit;

use App\Services\RabbitMQ\RabbitMQPublisher;
use PhpAmqpLib\Channel\AMQPChannel;
use PhpAmqpLib\Connection\AbstractConnection;
use PhpAmqpLib\Exception\AMQPTimeoutException;
use PhpAmqpLib\Message\AMQPMessage;
use RuntimeException;
use Tests\TestCase;

class RabbitMQPublisherTest extends TestCase
{
    public function test_config_rabbitmq_uses_atk_mart_namespace(): void
    {
        $this->assertSame('/atk-mart', config('rabbitmq.vhost'));
        $this->assertSame('atk_mart.events', config('rabbitmq.exchange'));
        $this->assertSame('topic', config('rabbitmq.exchange_type'));
        $this->assertGreaterThan(0, config('rabbitmq.connection_timeout'));
        $this->assertGreaterThan(0, config('rabbitmq.heartbeat'));
    }

    public function test_publish_declares_durable_topic_exchange_sends_persistent_json_and_closes(): void
    {
        $channel = $this->createMock(AMQPChannel::class);
        $connection = $this->createMock(AbstractConnection::class);

        $connection->expects($this->once())
            ->method('channel')
            ->willReturn($channel);

        $channel->expects($this->once())
            ->method('exchange_declare')
            ->with('atk_mart.events', 'topic', false, true, false);

        $channel->expects($this->once())
            ->method('basic_publish')
            ->with(
                $this->callback(function (AMQPMessage $msg): bool {
                    $decoded = json_decode($msg->getBody(), true);
                    return $msg->get('content_type') === 'application/json'
                        && $msg->get('delivery_mode') === AMQPMessage::DELIVERY_MODE_PERSISTENT
                        && ($decoded['event'] ?? null) === 'OrderCreated'
                        && ($decoded['order_id'] ?? null) === 101;
                }),
                'atk_mart.events',
                'order.created'
            );

        $channel->expects($this->once())->method('close');
        $connection->expects($this->once())->method('close');

        $publisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic'],
            fn () => $connection
        );

        $publisher->publish('order.created', [
            'event' => 'OrderCreated',
            'order_id' => 101,
        ]);
    }

    public function test_publish_closes_channel_and_connection_on_exception(): void
    {
        $channel = $this->createMock(AMQPChannel::class);
        $connection = $this->createMock(AbstractConnection::class);

        $connection->expects($this->once())
            ->method('channel')
            ->willReturn($channel);

        $channel->expects($this->once())
            ->method('exchange_declare');

        $channel->expects($this->once())
            ->method('basic_publish')
            ->willThrowException(new RuntimeException('Broker publish failed'));

        $channel->expects($this->once())->method('close');
        $connection->expects($this->once())->method('close');

        $publisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic'],
            fn () => $connection
        );

        $this->expectException(RuntimeException::class);
        $this->expectExceptionMessage('Broker publish failed');

        $publisher->publish('order.created', ['order_id' => 999]);
    }

    public function test_publish_rejects_empty_routing_key(): void
    {
        $publisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic'],
            fn () => $this->createMock(AbstractConnection::class)
        );

        $this->expectException(RuntimeException::class);
        $publisher->publish('   ', ['ok' => true]);
    }

    public function test_publish_enables_confirm_mode_and_waits_for_confirmation_before_closing(): void
    {
        $callOrder = [];
        $channel = $this->createMock(AMQPChannel::class);
        $connection = $this->createMock(AbstractConnection::class);

        $connection->expects($this->once())
            ->method('channel')
            ->willReturn($channel);

        $channel->expects($this->once())
            ->method('set_nack_handler')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'set_nack_handler';
            });

        $channel->expects($this->once())
            ->method('confirm_select')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'confirm_select';
            });

        $channel->expects($this->once())
            ->method('exchange_declare')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'exchange_declare';
            });

        $channel->expects($this->once())
            ->method('basic_publish')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'basic_publish';
            });

        $channel->expects($this->once())
            ->method('wait_for_pending_acks')
            ->with(5.0)
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'wait_for_pending_acks';
            });

        $channel->expects($this->once())
            ->method('close')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'channel_close';
            });

        $connection->expects($this->once())
            ->method('close')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'connection_close';
            });

        $publisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic', 'publish_confirm_timeout' => 5.0],
            fn () => $connection
        );

        $publisher->publish('atk_mart.order.created', ['order_id' => 501]);

        $this->assertSame([
            'set_nack_handler',
            'confirm_select',
            'exchange_declare',
            'basic_publish',
            'wait_for_pending_acks',
            'channel_close',
            'connection_close',
        ], $callOrder);
    }

    public function test_publish_throws_and_closes_when_broker_confirm_times_out(): void
    {
        $channel = $this->createMock(AMQPChannel::class);
        $connection = $this->createMock(AbstractConnection::class);

        $connection->expects($this->once())->method('channel')->willReturn($channel);
        $channel->expects($this->once())->method('confirm_select');
        $channel->expects($this->once())->method('basic_publish');
        $channel->expects($this->once())
            ->method('wait_for_pending_acks')
            ->willThrowException(new AMQPTimeoutException('Confirm timeout'));

        $channel->expects($this->once())->method('close');
        $connection->expects($this->once())->method('close');

        $publisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic'],
            fn () => $connection
        );

        $this->expectException(RuntimeException::class);
        $this->expectExceptionMessage('Konfirmasi publikasi RabbitMQ gagal atau timeout');

        $publisher->publish('atk_mart.order.created', ['order_id' => 502]);
    }

    public function test_publish_throws_and_closes_when_broker_nacks_message(): void
    {
        $nackCallback = null;
        $channel = $this->createMock(AMQPChannel::class);
        $connection = $this->createMock(AbstractConnection::class);

        $connection->expects($this->once())->method('channel')->willReturn($channel);
        $channel->expects($this->once())
            ->method('set_nack_handler')
            ->willReturnCallback(static function (callable $cb) use (&$nackCallback): void {
                $nackCallback = $cb;
            });
        $channel->expects($this->once())->method('confirm_select');
        $channel->expects($this->once())->method('basic_publish');
        $channel->expects($this->once())
            ->method('wait_for_pending_acks')
            ->willReturnCallback(static function () use (&$nackCallback): void {
                if ($nackCallback !== null) {
                    $nackCallback(new AMQPMessage('{}'));
                }
            });

        $channel->expects($this->once())->method('close');
        $connection->expects($this->once())->method('close');

        $publisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic'],
            fn () => $connection
        );

        $this->expectException(RuntimeException::class);
        $this->expectExceptionMessage('ditolak (NACK) oleh broker');

        $publisher->publish('atk_mart.order.created', ['order_id' => 503]);
    }
}
