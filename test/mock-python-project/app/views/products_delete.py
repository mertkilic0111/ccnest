"""products_delete view — mock Django handler for ccnest CI."""

from django.contrib.auth.decorators import login_required
from django.http import JsonResponse
from django.views.decorators.http import require_POST

from app.sanitize import sanitize


@login_required
@require_POST
def products_delete(request):
    payload = sanitize(request.POST.dict())
    return JsonResponse({"ok": True, "action": "products_delete", "echo": payload})
