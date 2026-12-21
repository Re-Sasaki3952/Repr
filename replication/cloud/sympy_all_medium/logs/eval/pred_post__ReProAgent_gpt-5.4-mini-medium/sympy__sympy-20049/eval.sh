#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d57aaf064041fe52c0fa357639b069100f8b28e1 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d57aaf064041fe52c0fa357639b069100f8b28e1
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/physics/vector/point.py b/sympy/physics/vector/point.py
--- a/sympy/physics/vector/point.py
+++ b/sympy/physics/vector/point.py
@@ -483,19 +483,49 @@ def vel(self, frame):
         Examples
         ========
 
-        >>> from sympy.physics.vector import Point, ReferenceFrame
+        >>> from sympy.physics.vector import Point, ReferenceFrame, dynamicsymbols
         >>> N = ReferenceFrame('N')
         >>> p1 = Point('p1')
         >>> p1.set_vel(N, 10 * N.x)
         >>> p1.vel(N)
         10*N.x
 
+        Velocities will be automatically calculated if possible, otherwise a ``ValueError`` will be returned. If it is possible to calculate multiple different velocities from the relative points, the points defined most directly relative to this point will be used. In the case of inconsistent relative positions of points, incorrect velocities may be returned. It is up to the user to define prior relative positions and velocities of points in a self-consistent way.
+
+        >>> p = Point('p')
+        >>> q = dynamicsymbols('q')
+        >>> p.set_vel(N, 10 * N.x)
+        >>> p2 = Point('p2')
+        >>> p2.set_pos(p, q*N.x)
+        >>> p2.vel(N)
+        (Derivative(q(t), t) + 10)*N.x
+
         """
 
         _check_frame(frame)
         if not (frame in self._vel_dict):
-            raise ValueError('Velocity of point ' + self.name + ' has not been'
+            visited = []
+            queue = [self]
+            while queue: #BFS to find nearest point
+                node = queue.pop(0)
+                if node not in visited:
+                    visited.append(node)
+                    for neighbor, neighbor_pos in node._pos_dict.items():
+                        try:
+                            neighbor_pos.express(frame) #Checks if pos vector is valid
+                        except ValueError:
+                            continue
+                        try :
+                            neighbor_velocity = neighbor._vel_dict[frame] #Checks if point has its vel defined in req frame
+                        except KeyError:
+                            queue.append(neighbor)
+                            continue
+                        self.set_vel(frame, self.pos_from(neighbor).dt(frame) + neighbor_velocity)
+                        return self._vel_dict[frame]
+            else:
+                raise ValueError('Velocity of point ' + self.name + ' has not been'
                              ' defined in ReferenceFrame ' + frame.name)
+
         return self._vel_dict[frame]
 
     def partial_velocity(self, frame, *gen_speeds):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-20049.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-20049.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-20049.py
@@ -0,0 +1,13 @@
+from sympy.physics.vector import Point, ReferenceFrame, dynamicsymbols
+
+
+def test_point_vel_infers_from_position_relation():
+    N = ReferenceFrame("N")
+    q = dynamicsymbols("q")
+
+    O = Point("O")
+    O.set_vel(N, 0)
+
+    P = O.locatenew("P", q * N.x + 2 * q * N.y)
+
+    assert P.vel(N) == q.diff() * N.x + 2 * q.diff() * N.y

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/physics/vector/point\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-20049.p
cat coverage.cover
git checkout d57aaf064041fe52c0fa357639b069100f8b28e1
git apply /root/pre_state.patch
