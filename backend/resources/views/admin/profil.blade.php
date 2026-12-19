@extends('admin.layout')
@section('title', 'Pengaturan Profil Pengelola')

@section('content')
<div class="max-w-xl bg-white p-6 rounded-2xl border border-slate-200">
    <form method="POST" action="{{ route('admin.profil.update') }}" class="space-y-4">
        @csrf @method('PUT')
        <div>
            <label class="block text-sm font-medium mb-1">Nama</label>
            <input name="name" value="{{ old('name', $user->name) }}" required class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
        </div>
        <div>
            <label class="block text-sm font-medium mb-1">Email</label>
            <input name="email" type="email" value="{{ old('email', $user->email) }}" required class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
        </div>
        <hr class="border-slate-200">
        <div>
            <label class="block text-sm font-medium mb-1">Password Saat Ini (wajib jika mengganti password)</label>
            <input name="current_password" type="password" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
        </div>
        <div>
            <label class="block text-sm font-medium mb-1">Password Baru (opsional)</label>
            <input name="password" type="password" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
        </div>
        <div>
            <label class="block text-sm font-medium mb-1">Konfirmasi Password Baru</label>
            <input name="password_confirmation" type="password" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
        </div>
        <button type="submit" class="px-5 py-2.5 rounded-xl bg-slate-900 text-white text-sm font-semibold">Simpan Perubahan</button>
    </form>
</div>
@endsection
