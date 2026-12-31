"""Use the RC1 input probes. Start co-op before probing Puzzle Help.
Check the initial dialog separately with tests/stages/entry.py.
"""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'input'))
import driver

base_enter=driver.enter

def enter(page,mode):
    child=base_enter(page,mode)
    if mode=='perspective-break':
        modal=child.locator('#modal[data-wc-entry]')
        driver.expect(modal).to_be_visible()
        modal.get_by_role('button',name='Start two players',exact=True).click()
        driver.expect(child.locator('#modal')).to_be_hidden()
        driver.expect(child.locator('#help')).to_be_enabled()
    return child

if __name__=='__main__':
    driver.enter=enter
    driver.main()
