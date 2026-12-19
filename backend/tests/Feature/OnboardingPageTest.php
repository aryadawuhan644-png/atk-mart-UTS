<?php

namespace Tests\Feature;

use Tests\TestCase;

class OnboardingPageTest extends TestCase
{
    public function test_homepage_renders_the_onboarding_inertia_page(): void
    {
        $this->get('/')
            ->assertRedirect(route('login'));

        $this->get(route('login'))
            ->assertOk()
            ->assertSee('ATK Mart Aoen');
    }
}
