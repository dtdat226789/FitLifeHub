// Vô hiệu nút submit sau khi bấm để tránh gửi trùng; hiện chữ "Đang xử lý..."
document.addEventListener('submit', function (e) {
    const btn = e.submitter;
    if (btn && !btn.dataset.noLock) {
        setTimeout(() => { btn.disabled = true; btn.dataset.text = btn.innerHTML; btn.innerHTML = 'Đang xử lý...'; }, 0);
    }
});
